"""SQLite-only integration checks for literal SQL in B2 and B4 candidate. Not C# runtime tests."""
import re, unittest
from pathlib import Path
from test_stock_sql import fixture, flag
P=Path(__file__).resolve().parents[1]/'DG_TonKhoBTP_v02/Database/Kho/XuatKho'
exp=(P/'ExecutionEdit_DB.Export.cs').read_text(encoding='utf-8-sig')
plan=(P/'LapKeHoachCatDay_DB.cs').read_text(encoding='utf-8-sig')
cut,take=re.search(r'string sql = row.Kind == "CUT" \? @"([\s\S]+?)" : row.Kind == "TAKE" \? @"([\s\S]+?)" : "";',exp).groups()
qc=re.search(r'new SQLiteCommand\(@"(\s*WITH TakeHistory AS \([\s\S]*?)", conn\)',plan).group(1)
parts=re.search(r'const string sql = @"(\s*SELECT kh\.id AS KeHoachHang_ID,\s*n\.id AS Nhom_ID,[\s\S]*?)";',plan).group(1)
class TestSql(unittest.TestCase):
 def setUp(self):
  self.c=fixture(); self.c.row_factory=__import__('sqlite3').Row
  self.c.execute("UPDATE TTThanhPham SET MaBin='LOT-123/1' WHERE id=10")
  self.c.execute("INSERT INTO B3QrSuDung(RawQr,TrangThai,LichSuLayCuon_ID,NguoiThucHien) VALUES('cuontp;123;500;QA1','DA_LAY_NGUYEN',1,'qa')")
 def tearDown(self): self.c.close()
 def rows(self,sql):return self.c.execute(sql,{'id':1,'item':40,'plan':1,'planId':1}).fetchall()
 def test_cut_variance(self):
  self.c.execute('UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=180 WHERE id=60')
  r=self.rows(cut); self.assertEqual(len(r),1); self.assertEqual(r[0]['ActualLength'],200)
 def test_cut_invalid_markers(self):
  self.c.execute('UPDATE LichSuCat SET SoDauCat=299 WHERE id=1'); self.assertEqual(self.rows(cut),[])
  self.c.execute('UPDATE LichSuCat SET SoDauCat=-200,SoCuoiCat=0 WHERE id=1'); self.assertEqual(self.rows(cut),[])
 def test_take_identity_and_qty(self):
  self.assertEqual(self.rows(take)[0]['RawQr'],'cuontp;123;500;QA1'); self.c.execute('UPDATE LichSuLayCuon SET SoLuong=2 WHERE id=1'); self.assertEqual(self.rows(take),[])
 def test_take_missing_link(self):
  self.c.execute('DELETE FROM B3QrSuDung'); self.assertEqual(self.rows(take),[])
 def test_progress_export_cancel(self):
  self.assertEqual((self.rows(qc)[0]['Done'],self.rows(qc)[0]['Exported']), (1,0)); self.assertEqual(self.rows(parts)[0]['DaXuat'],0)
  flag(self.c,'LichSuLayCuon',1); flag(self.c,'LichSuCat',1)
  self.assertEqual(self.rows(qc)[0]['Exported'],1); self.assertEqual(self.rows(parts)[0]['DaXuat'],1)
  flag(self.c,'LichSuCat',0); self.assertEqual(self.rows(parts)[0]['DaXuat'],0)
 def test_progress_bad_product(self):
  self.c.execute("INSERT INTO DanhSachMaSP(id,Ten,Ma) VALUES(2,'B','B')")
  self.c.execute('UPDATE TTThanhPham SET DanhSachSP_ID=2 WHERE id=10'); flag(self.c,'LichSuLayCuon',1); flag(self.c,'LichSuCat',1)
  self.assertEqual(self.rows(qc)[0]['Valid'],0); self.assertEqual(self.rows(qc)[0]['Exported'],0); self.assertEqual(self.rows(parts)[0]['LienKetHopLe'],0)
if __name__=='__main__':unittest.main(verbosity=2)
