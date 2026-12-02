using DG_TonKhoBTP_v02.Database.Kho.XuatKho;
using DG_TonKhoBTP_v02.Models.Kho.XuatKho;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.Linq;
using System.Windows.Forms;

namespace DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.XuatKho
{
    public partial class Frm_ChiTietThucHienKeHoach
    {
        private sealed class ObservationInput
        {
            internal string Length = "", Start = "", End = "";
            internal int Direction;
        }
        private readonly Dictionary<string, ObservationInput> _editorInputs = new Dictionary<string, ObservationInput>();
        private readonly List<ExecutionNumberingBoundary> _numberingBoundaries = new List<ExecutionNumberingBoundary>();
        private ExecutionReconciliationPreview? _reconciliationPreview;

        private IEnumerable<ExecutionDetailRow> DisplayRows()
        {
            var chainTokens = new HashSet<string>(_snapshot.ReelChainRows.Select(x => x.OperationToken));
            return _snapshot.Rows.Where(x => x.Kind == "TAKE")
                .Concat(_snapshot.ReelChainRows.OrderBy(x => x.CutSequence))
                .Concat(_snapshot.Rows.Where(x => x.Kind != "TAKE" && !chainTokens.Contains(x.OperationToken)));
        }
        private bool HasObservationInputs => _editorInputs.Any(p => InputDiffers(p.Key, p.Value));
        private ExecutionDetailRow? ObservationRow(string token) => _snapshot.ReelChainRows.Concat(_snapshot.Rows).FirstOrDefault(x => x.OperationToken == token);
        private bool InputDiffers(string token, ObservationInput input)
        {
            var row = ObservationRow(token);
            return row == null || !ParseLength(input.Length, out int length) || !ParseMarker(input.Start, out int start) ||
                !ParseMarker(input.End, out int end) || length != row.ActualCutLength || start != row.AfterStart ||
                end != row.AfterEnd || input.Direction != row.CutDirection;
        }
        private static bool ParseMarker(string text, out int value) => int.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out value) && value >= 0;

        private void ConfigureReconciliationControls()
        {
            var grid = grvDsChiTietCuon;
            grid.Columns.Insert(0, new DataGridViewTextBoxColumn { Name = "colMaKeHoach", HeaderText = "Kế hoạch", Width = 100, ReadOnly = true });
            grid.Columns["colChieuDai"].HeaderText = "Kế hoạch (m)";
            grid.Columns.Insert(3, new DataGridViewTextBoxColumn { Name = "colChieuDaiThucTe", HeaderText = "Thực tế (m)", Width = 85, ReadOnly = true });
            grid.Columns.Insert(4, new DataGridViewTextBoxColumn { Name = "colDoiChieu", HeaderText = "Đối chiếu", Width = 160, ReadOnly = true });
            grid.Columns["colMaCuon"].MinimumWidth = 125;
            label13.Text = "Đang ghi trong hệ thống"; label8.Text = "Đối chiếu thực tế sau lần cắt";
            label14.Text = "Thực tế đã lưu (m)"; label15.Text = "Thực tế cắt (m)";
            label9.Text = "Số đầu còn lại"; label10.Text = "Số cuối còn lại"; label11.Text = "Chiều cắt";
            tableLayoutPanel3.SuspendLayout();
            tableLayoutPanel3.RowCount = 8;
            tableLayoutPanel3.SetCellPosition(label12, new TableLayoutPanelCellPosition(0, 6));
            tableLayoutPanel3.SetCellPosition(rtbLyDoSua, new TableLayoutPanelCellPosition(0, 7));
            foreach (Control control in new Control[] { label13, label8, label12, rtbLyDoSua })
                tableLayoutPanel3.SetColumnSpan(control, 4);
            int[] heights = { 26, 30, 28, 28, 30, 28, 24, 65 };
            tableLayoutPanel3.RowStyles.Clear();
            foreach (int height in heights) tableLayoutPanel3.RowStyles.Add(new RowStyle(SizeType.Absolute, height));
            tableLayoutPanel3.Height = heights.Sum() + 6; tableLayoutPanel2.Height = 130;
            tableLayoutPanel3.ResumeLayout();
            tabPage1.AutoScroll = true; tableLayoutPanel4.Height = 112;
            var area = Screen.FromControl(this).WorkingArea;
            MinimumSize = new Size(1100, 700);
            ClientSize = new Size(Math.Max(1100, Math.Min(1480, area.Width - 48)), Math.Max(700, Math.Min(850, area.Height - 60)));
            ClientSizeChanged += (s, e) => FitReconciliationColumns();
            Layout += (s, e) => FitReconciliationColumns();
            FitReconciliationColumns();
            tbxSoDau_Sua.TextChanged += (s, e) => ReconciliationInputChanged();
            tbxSoCuoi_Sua.TextChanged += (s, e) => ReconciliationInputChanged();
        }

        private void FitReconciliationColumns()
        {
            int width = Math.Max(460, (int)(ClientSize.Width * .52));
            if (panel1.Width != width) panel1.Width = width;
        }

        private ObservationInput ReadObservationInput() => new ObservationInput { Length = textBox2.Text, Start = tbxSoDau_Sua.Text,
            End = tbxSoCuoi_Sua.Text, Direction = cbxChieu.SelectedValue is int direction ? direction : 0 };

        private void BindObservationEditor(ExecutionDetailRow row, bool undoing)
        {
            _editorInputs.TryGetValue(row.OperationToken, out var input);
            textBox2.Text = input?.Length ?? row.ActualCutLength?.ToString(CultureInfo.InvariantCulture) ?? "";
            tbxSoDau_Sua.Text = input?.Start ?? row.AfterStart.ToString(CultureInfo.InvariantCulture);
            tbxSoCuoi_Sua.Text = input?.End ?? row.AfterEnd.ToString(CultureInfo.InvariantCulture);
            cbxChieu.SelectedValue = input?.Direction ?? row.CutDirection;
            bool editable = !_saving && _snapshot.EditingEnabled && row.PlanStatus == "ACTIVE" && !undoing;
            textBox2.ReadOnly = tbxSoDau_Sua.ReadOnly = tbxSoCuoi_Sua.ReadOnly = !editable;
            tbxSoDau_Sua.Enabled = tbxSoCuoi_Sua.Enabled = true;
            cbxChieu.Enabled = editable;
        }
        private void BindReconciliationState(ExecutionDetailRow? row)
        {
            if (!IsCutEditor(row)) { tbxSoDau_Sua.ReadOnly = tbxSoCuoi_Sua.ReadOnly = true; }
            RenderReconciliationPreview();
        }
        private void ReconciliationInputChanged()
        {
            var row = SelectedRow();
            if (_binding || _saving || !IsCutEditor(row) || row!.PlanStatus != "ACTIVE" || textBox2.ReadOnly) return;
            _editorInputs[row.OperationToken] = ReadObservationInput();
            Changed();
        }
        private bool TryReadObservation(string token, ObservationInput input, out ExecutionCutObservation observation)
        {
            observation = new ExecutionCutObservation { OperationToken = token };
            if (!ParseLength(input.Length, out int length) || !ParseMarker(input.Start, out int start) ||
                !ParseMarker(input.End, out int end) || (input.Direction != 1 && input.Direction != -1)) return false;
            observation.ActualLength = length; observation.AfterStart = start; observation.AfterEnd = end;
            observation.CutDirection = input.Direction; observation.Confirmed = true; observation.Note = rtbLyDoSua.Text;
            return true;
        }
        private string ObservationInputError()
        {
            foreach (var pair in _editorInputs)
            {
                var row = ObservationRow(pair.Key);
                if (row == null || row.PlanStatus != "ACTIVE") return "Lần cắt đang sửa không còn ở trạng thái cho phép chỉnh sửa.";
                if (!TryReadObservation(pair.Key, pair.Value, out _))
                    return row.PlanCode + " · đoạn #" + row.DetailId + ": nhập chiều dài dương và các mốc bằng mét nguyên không âm, chiều cắt hợp lệ.";
            }
            return "";
        }
        private void RefreshLocalReconciliation()
        {
            // Raw inputs are authoritative: invalid text must remove an older valid observation.
            foreach (string token in _draft.Observations.Keys.ToList()) _draft.RemoveObservation(token);
            foreach (var pair in _editorInputs.ToList())
            {
                if (!InputDiffers(pair.Key, pair.Value)) { _editorInputs.Remove(pair.Key); continue; }
                if (ObservationRow(pair.Key)?.PlanStatus == "ACTIVE" && TryReadObservation(pair.Key, pair.Value, out var observation))
                    _draft.SetObservation(observation);
            }
            _numberingBoundaries.Clear(); _reconciliationPreview = null;
            if (_draft.HasObservations && _snapshot.CutContext != null)
            {
                var observations = _draft.Observations.Values.Select(x => { var copy = x.Copy(); copy.ConfirmNumberingChange = true; return copy; }).ToList();
                var plan = ExecutionReconciliationPlanner.Build(_snapshot.CutContext, observations);
                _reconciliationPreview = plan.Preview; _numberingBoundaries.AddRange(plan.Boundaries);
            }
            if (_reconciliationPreview != null)
                foreach (var balance in _reconciliationPreview.ReelBalances.Values)
                    if (_snapshot.ReelBalances.TryGetValue(balance.ReelId, out var stored)) balance.ReservedLength = stored.ReservedLength;
            RenderReconciliationPreview();
        }

        private ExecutionEditRequest BuildReconciliationPreviewRequest()
        {
            var request = BuildRequest();
            var tokens = new HashSet<string>(_numberingBoundaries.Select(x => x.NextOperationToken));
            foreach (var observation in request.CutObservations) observation.ConfirmNumberingChange = tokens.Contains(observation.OperationToken);
            return request;
        }

        private string NumberingConfirmationText(IReadOnlyCollection<ExecutionNumberingBoundary> boundaries)
        {
            var lines = new List<string> { "Các thay đổi mốc / chiều dưới đây giữ nguyên chiều dài trước cắt:" };
            foreach (var boundary in boundaries)
            {
                var row = ObservationRow(boundary.NextOperationToken)!;
                lines.Add("Cuộn " + _snapshot.Reels[row.ReelId!.Value].Code + " · " + row.PlanCode + " · đoạn #" + row.DetailId +
                    ": mốc " + boundary.BeforeStart + " → " + boundary.BeforeEnd + " đổi thành " + boundary.AfterStart + " → " + boundary.AfterEnd +
                    "; chiều dài " + Math.Abs((long)boundary.BeforeEnd - boundary.BeforeStart) + " m.");
            }
            lines.Add("Chỉ xác nhận khi thực tế có đổi mốc đánh số hoặc chiều dây. Bạn xác nhận các thay đổi này?");
            return string.Join(Environment.NewLine, lines);
        }
        private void RenderReconciliationPreview()
        {
            foreach (DataGridViewRow r in grvDsChiTietCuon.Rows)
            {
                var row = (ExecutionDetailRow)r.Tag;
                var c = _reconciliationPreview?.Rows.FirstOrDefault(x => x.Stored.OperationToken == row.OperationToken);
                string state = c?.State == ExecutionReconciliationState.NeedsPrevious ? "Cần kiểm tra lần trước" :
                    c?.State == ExecutionReconciliationState.Confirmed ? "Đã nhập thực tế" :
                    c?.State == ExecutionReconciliationState.Recalculated ? "Sẽ tính lại mốc" :
                    _editorInputs.ContainsKey(row.OperationToken) && !_draft.Observations.ContainsKey(row.OperationToken) ? "Số liệu chưa hợp lệ" : "";
                r.Cells["colDoiChieu"].Value = state;
                r.Cells["colDoiChieu"].ToolTipText = c?.Message ?? state;
            }
        }

        private string ReconciliationStatusText()
        {
            string inputError = ObservationInputError();
            if (inputError.Length > 0) return inputError;
            if (_reconciliationPreview?.Valid == false)
            {
                var error = _reconciliationPreview.ErrorsByKey.First();
                var row = _snapshot.ReelChainRows.FirstOrDefault(x => x.OperationToken == error.Key);
                return (row == null ? "" : row.PlanCode + " · đoạn #" + row.DetailId + ": ") + error.Value +
                    " Chọn lần cắt cần kiểm tra trong bảng.";
            }
            if (_reconciliationPreview?.ReelBalances.Count > 0)
                return string.Join(Environment.NewLine, _reconciliationPreview.ReelBalances.Values.Select(b =>
                    "Cuộn " + _snapshot.Reels[b.ReelId].Code + ": tồn " + _snapshot.Reels[b.ReelId].Length + " → " + b.StockLength +
                    " m · Đặt trước " + b.ReservedLength + " m" + (b.Shortage > 0 ? " · Thiếu " + b.Shortage +
                    " m; cần xử lý kế hoạch trước khi cắt tiếp." : "."))) +
                    (_numberingBoundaries.Count > 0 ? Environment.NewLine + "Có thay đổi mốc / chiều cần xác nhận khi lưu." : "");
            var shortage = _snapshot.ReelBalances.Values.FirstOrDefault(x => x.Shortage > 0);
            if (shortage != null) return "Cuộn " + _snapshot.Reels[shortage.ReelId].Code + " đang thiếu " + shortage.Shortage +
                " m so với đặt trước. Điều chỉnh thực tế vẫn được lưu.";
            return HasCutImpact ? CutImpactMessage : "";
        }
    }
}
