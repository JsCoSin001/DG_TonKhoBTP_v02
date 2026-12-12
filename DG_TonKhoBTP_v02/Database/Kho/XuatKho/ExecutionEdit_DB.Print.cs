using System;
using System.Collections.Generic;
using System.Data;
using System.Data.SQLite;
using System.Globalization;
using System.Linq;
using DG_TonKhoBTP_v02.Models;
using DG_TonKhoBTP_v02.Models.Kho.XuatKho;
using DG_TonKhoBTP_v02.Database.ChatLuong;

namespace DG_TonKhoBTP_v02.Database.Kho.XuatKho
{
    internal sealed class ExecutionPrintItem
    {
        public string Key { get; set; } = "";
        public string Caption { get; set; } = "";
        public bool Exported { get; set; }
        public PrinterModel Label { get; set; } = new PrinterModel();
        public string Fingerprint => ExecutionEditAudit.Json(new { Key, Exported, Label });
    }
    internal sealed class ExecutionPrintList
    {
        public List<ExecutionPrintItem> Items { get; } = new List<ExecutionPrintItem>();
        public List<string> Warnings { get; } = new List<string>();
    }
    internal static partial class ExecutionEdit_DB
    {
        private static string QrEscape(string value)
        {
            if (string.IsNullOrWhiteSpace(value) || value.Any(char.IsControl)) throw new InvalidOperationException("Mã QR không hợp lệ.");
            return Uri.EscapeDataString(value).Replace("!", "%21").Replace("'", "%27").Replace("(", "%28").Replace(")", "%29").Replace("*", "%2A");
        }
        internal static string BuildCutExportQr(long historyId, string product, int length, int start, int end, long reelId, string plan)
        {
            if (historyId<=0 || reelId<=0 || length<=0 || start<0 || end<0 || Math.Abs((long)start-end)!=length)
                throw new InvalidOperationException("Thông số kiện cắt không hợp lệ.");
            string qr = string.Join(";", "xuat", "v1", "le", historyId.ToString(CultureInfo.InvariantCulture), QrEscape(product),
                length.ToString(CultureInfo.InvariantCulture), start.ToString(CultureInfo.InvariantCulture), end.ToString(CultureInfo.InvariantCulture),
                reelId.ToString(CultureInfo.InvariantCulture), QrEscape(plan));
            if (qr.Length > 2000) throw new InvalidOperationException("QR quá dài.");
            return qr;
        }
        private static ExecutionPrintItem MakeLabel(string key, string title, string qr, string name, string product, string lot,
            long length, bool exported, string note)
        {
            if (string.IsNullOrWhiteSpace(qr) || qr.Length > 2000 || qr.Any(char.IsControl) || length<=0)
                throw new InvalidOperationException("Không có QR/chiều dài hợp lệ để in.");
            return new ExecutionPrintItem { Key=key, Caption=title + " · " + length + " m" + (exported?" · Đã xuất":""), Exported=exported,
                Label=new PrinterModel { MaBin=qr, MaSP=product, TenSP=name, Lot=lot, ChieuDai=length.ToString(CultureInfo.InvariantCulture),
                    AnDonViKhiGiaTriRong=true, GhiChu=note, NgaySX="", CaSX="", TenCN="", DanhGia="", KhoiLuong="" } };
        }
        internal static ExecutionPrintList ReadPrintItems(long? planId, LapKeHoachCatDay_GridRow model)
        {
            var result=new ExecutionPrintList(); var lots=new List<string>(); long before;
            using (var conn=DB_Base.OpenConnection())
            using (var tx=conn.BeginTransaction(true))
            {
                before=N(Table(conn,tx,"SELECT GiaTri FROM B3PhienBanDuLieu WHERE Khoa='FACTORY'").Rows[0],"GiaTri");
                var reelIds=new HashSet<long>();
                if (model.TonCuonLe_ID.HasValue) reelIds.Add(model.TonCuonLe_ID.Value);
                if (model.DaTonTaiTrongDB && planId.HasValue && model.KeHoachHang_ID.HasValue)
                {
                    var queries=new List<ExecutionDetailQuery> { new ExecutionDetailQuery(planId.Value,model.KeHoachHang_ID.Value,model.QuyCachCuonChan_ID,model.TonCuonLe_ID) };
                    if (model.QuyCachCuonChan_ID.HasValue)
                    {
                        foreach (DataRow g in Table(conn,tx,@"SELECT DISTINCT TonCuonLe_ID FROM KeHoachCatNhom WHERE KeHoachHang_ID=@item AND QuyCachCuonChan_ID=@qc AND TonCuonLe_ID IS NOT NULL",
                            "@item",model.KeHoachHang_ID.Value,"@qc",model.QuyCachCuonChan_ID.Value).Rows)
                        { long id=N(g,"TonCuonLe_ID"); queries.Add(new ExecutionDetailQuery(planId.Value,model.KeHoachHang_ID.Value,null,id)); reelIds.Add(id); }
                    }
                    foreach (var q in queries)
                    {
                        var snapshot=Load(conn,tx,q);
                        foreach (var row in snapshot.Rows.Where(r=>r.Done))
                        {
                            try
                            {
                                var data=ValidateExportLineage(conn,tx,q,row);
                                if (N(data,"DanhSachMaSP_ID")!=model.DanhSachMaSP_ID) throw new InvalidOperationException("Sai sản phẩm.");
                                result.Items.Add(MakeExecutionLabel(row, data));
                            }
                            catch (Exception ex) { result.Warnings.Add(row.RowKey+": "+ex.Message); }
                        }
                    }
                }
                foreach (long id in reelIds)
                {
                    var data=Table(conn,tx,@"SELECT t.MaCuon,t.SoDau,t.SoCuoi,sp.Ma,sp.Ten FROM TonCuonLe t JOIN TTThanhPham tp ON tp.id=t.TTThanhPham_ID
                        JOIN TTCuonDay cd ON cd.id=t.TTCuonDay_ID JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID AND nk.TTThanhPham_ID=tp.id
                        JOIN DanhSachMaSP sp ON sp.id=tp.DanhSachSP_ID WHERE t.id=@id AND sp.id=@product AND tp.NhapKho=1 AND tp.Temp=0 AND t.TrangThai='ACTIVE' AND t.SoDau<>t.SoCuoi",
                        "@id",id,"@product",model.DanhSachMaSP_ID);
                    if (data.Rows.Count==1)
                    {
                        var d=data.Rows[0]; long a=N(d,"SoDau"), b=N(d,"SoCuoi"); string qr=T(d,"MaCuon");
                        result.Items.Add(MakeLabel("REEL:"+id,"Nguồn lẻ "+qr,qr,T(d,"Ten"),T(d,"Ma"),qr,Math.Abs(a-b),false,$"Mốc {a} → {b}"));
                    }
                }
                if (model.LoaiDong==LapKeHoachCatDay_LoaiDong.CuonChan)
                {
                    foreach (DataRow d in Table(conn,tx,@"SELECT DISTINCT tp.MaBin,tp.GhiChu FROM TTThanhPham tp JOIN TTNhapKhoTP nk ON nk.TTThanhPham_ID=tp.id
                        JOIN TTCuonDay cd ON cd.ThongTinNhapKho_ID=nk.id WHERE tp.DanhSachSP_ID=@product AND tp.NhapKho=1 AND tp.Temp=0 AND cd.SoDau IS NULL AND cd.SoCuoi IS NULL AND cd.ChieuDai_1cuon=@length
                        AND cd.SoCuon>COALESCE((SELECT SUM(ls.SoLuong) FROM LichSuLayCuon ls WHERE ls.TTCuonDay_ID=cd.id),0)+(SELECT COUNT(DISTINCT lc.TonCuonLe_ID) FROM LichSuCat lc JOIN TonCuonLe t ON t.id=lc.TonCuonLe_ID WHERE lc.LoaiNguon='CUON_CHAN' AND t.TTCuonDay_ID=cd.id)",
                        "@product",model.DanhSachMaSP_ID,"@length",model.ChieuDai1Cuon).Rows)
                    { if(T(d,"GhiChu")==NhapKho_DB.GhiChuNguonTonDau) lots.Add(T(d,"MaBin")); else result.Warnings.Add("LOT "+T(d,"MaBin")+": không có định danh QR gốc của từng cuộn; không tạo QR thay thế."); }
                }
                tx.Commit();
            }
            // Reuse the existing B1 deterministic label reader; never invent a physical QR ordinal.
            foreach(string lotCode in lots)
            {
                try
                {
                    var lot=NhapKho_DB.DocLotTonDau(lotCode);
                    if(lot==null || !lot.LaTonDau) continue;
                    foreach(var tem in lot.Tem.Where(t=>t.CoTheIn && !t.LaCuonLe && t.ChieuDai==model.ChieuDai1Cuon))
                        result.Items.Add(MakeLabel("SOURCE:"+tem.RawQr,lot.MaBin+" · Cuộn "+tem.SoThuTu,tem.RawQr,lot.TenSP,lot.MaSP,lot.MaBin,tem.ChieuDai,false,"Tem nguồn B1"));
                }
                catch(Exception ex){result.Warnings.Add(lotCode+": "+ex.Message);}
            }
            using(var conn=DB_Base.OpenConnection())
            {
                long after=N(Table(conn,null,"SELECT GiaTri FROM B3PhienBanDuLieu WHERE Khoa='FACTORY'").Rows[0],"GiaTri");
                if(before!=after) throw new InvalidOperationException("Dữ liệu thay đổi khi tra tem. Vui lòng tra lại.");
            }
            var duplicate=new HashSet<string>(result.Items.GroupBy(i=>i.Label.MaBin,StringComparer.Ordinal).Where(g=>g.Count()>1).Select(g=>g.Key),StringComparer.Ordinal);
            if(duplicate.Count>0) { result.Warnings.Add("Bỏ qua QR trùng định danh: "+duplicate.Count); result.Items.RemoveAll(i=>duplicate.Contains(i.Label.MaBin)); }
            return result;
        }

        internal static ExecutionPrintItem ReadExecutionPrintItem(ExecutionDetailQuery query, ExecutionDetailRow expected)
        {
            using var conn = DB_Base.OpenConnection();
            using var tx = conn.BeginTransaction(true);
            var snapshot = Load(conn, tx, query);
            var row = snapshot.Rows.SingleOrDefault(r => r.Done && r.Kind == expected.Kind &&
                r.HistoryId == expected.HistoryId && r.RowKey == expected.RowKey);
            if (row == null || !row.ExportFlag.HasValue || ExecutionEditAudit.Json(row) != ExecutionEditAudit.Json(expected))
                throw new InvalidOperationException("Kiện đã thay đổi hoặc không còn hiệu lực. Vui lòng tải lại chi tiết trước khi in.");

            var item = MakeExecutionLabel(row, ValidateExportLineage(conn, tx, query, row));
            tx.Commit();
            return item;
        }

        private static ExecutionPrintItem MakeExecutionLabel(ExecutionDetailRow row, DataRow data)
        {
            bool cut = row.Kind == "CUT";
            string plan = T(data, "MaKeHoach");
            string product = T(data, "ProductCode");
            string qr = cut
                ? BuildCutExportQr(row.HistoryId, product, row.ActualCutLength!.Value, row.CutStart, row.CutEnd, row.ReelId!.Value, plan)
                : T(data, "RawQr");
            string note = "Kế hoạch " + plan + (cut ? $" · Mốc {row.CutStart} → {row.CutEnd}" : " · Lấy nguyên");
            string title = cut ? "Đoạn cắt #" + row.HistoryId : "Cuộn nguyên #" + row.HistoryId;
            return MakeLabel(row.Kind + ":" + row.HistoryId, title, qr, T(data, "ProductName"), product,
                T(data, "SourceCode"), N(data, "ActualLength"), row.ExportFlag == 1, note);
        }
    }
}
