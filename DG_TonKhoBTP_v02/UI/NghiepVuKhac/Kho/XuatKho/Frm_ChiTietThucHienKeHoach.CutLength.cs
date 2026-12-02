using DG_TonKhoBTP_v02.Models.Kho.XuatKho;
using System.Globalization;
namespace DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.XuatKho
{
    public partial class Frm_ChiTietThucHienKeHoach
    {
        private const string CutImpactMessage = "Đối chiếu chiều dài và mốc thực tế; kiểm tra các lần cắt liên quan trước khi lưu.";
        private bool HasCutImpact => _draft.HasObservations || HasObservationInputs || _markerInputs.Count != 0;
        private bool IsCutEditor(ExecutionDetailRow? row) => row?.ActualCutLength.HasValue == true && row.ReelId.HasValue && row.CutSequence > 0 && _snapshot.CutContext != null;
        private static bool ParseLength(string text, out int length) => int.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out length) && length > 0;
        private void SetCutLengthReadOnly(bool readOnly, bool reversed = false) { textBox2.ReadOnly = readOnly; }
        private void BindCutEditor(ExecutionDetailRow row, bool undoing) => BindObservationEditor(row, undoing);
        private void CutLengthChanged() => ReconciliationInputChanged();
        private void DirectionChanged()
        {
            if (_binding || _saving || !cbxChieu.Enabled) return;
            if (IsCutEditor(SelectedRow())) { ReconciliationInputChanged(); return; }
            if (!(cbxChieu.SelectedValue is int direction) || !(SelectedRow()?.ReelId is long id) || !_snapshot.Reels.TryGetValue(id, out var reel)) return;
            string start = tbxSoDau_Sua.Text; tbxSoDau_Sua.Text = tbxSoCuoi_Sua.Text; tbxSoCuoi_Sua.Text = start;
            int end = int.Parse(tbxSoCuoi_Sua.Text, CultureInfo.InvariantCulture);
            _draft.SetReelEdit(new ReelMarkerEdit { ReelId = id, NewEnd = end, NewDirection = direction, Reason = "MARKERS" });
            if (end == reel.End && direction == reel.Direction) _markerInputs.Remove(id);
            else _markerInputs[id] = new MarkerInput { End = tbxSoCuoi_Sua.Text, Direction = direction };
            Changed();
        }
    }
}
