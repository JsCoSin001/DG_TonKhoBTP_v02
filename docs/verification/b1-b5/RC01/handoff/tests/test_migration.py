import sqlite3, unittest, tempfile, shutil, sys, hashlib
from pathlib import Path
from b4_migration import apply, SchemaError, count_columns, SQL
FIXTURE=Path(__file__).resolve().parents[1]/'database/fixture-before.db'
FIELDS=('FlgXuatKho','NguoiXacNhanXuat','ThoiGianXuatKho','GhiChuXuatKho')
class MigrationTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.path=Path(self.tmp.name)/'test.db'; shutil.copyfile(FIXTURE,self.path)
        self.c=sqlite3.connect(self.path); self.c.execute('PRAGMA foreign_keys=ON')
        self.c.execute("INSERT INTO LichSuCat(id,KeHoachCatChiTiet_ID,TonCuonLe_ID,LoaiNguon,ChieuDaiCat,SoDauTruoc,SoCuoiTruoc,SoDauCat,SoCuoiCat,SoDauSau,SoCuoiSau,HeSoChieu,MaQuetThucTe,NguoiThucHien) VALUES(1,60,70,'CUON_LE',150,0,800,0,150,150,800,1,'LE-001','worker')")
        self.c.execute("INSERT INTO LichSuLayCuon(id,KeHoachHang_ID,TTCuonDay_ID,QuyCachCuonChan_ID,SoLuong,NguoiThucHien) VALUES(1,40,30,80,1,'worker')")
        self.c.commit()
    def tearDown(self): self.c.close(); self.tmp.cleanup()
    def test_01_legacy_defaults_and_rows(self):
        old={t:self.c.execute(f'SELECT * FROM {t}').fetchall() for t in ('LichSuCat','LichSuLayCuon')}
        self.assertEqual(count_columns(self.c),0); self.assertEqual(apply(self.c),'applied'); self.assertEqual(count_columns(self.c),8)
        for t,rows in old.items(): self.assertEqual(self.c.execute(f'SELECT * FROM {t}').fetchall(),[r+(0,None,None,None) for r in rows])
    def test_02_partial_all_counts_stop(self):
        for n in range(1,8):
            with self.subTest(n=n), sqlite3.connect(':memory:') as c:
                c.executescript('CREATE TABLE LichSuCat(id INTEGER); CREATE TABLE LichSuLayCuon(id INTEGER);')
                for t,f in [(t,f) for t in ('LichSuCat','LichSuLayCuon') for f in FIELDS][:n]: c.execute(f'ALTER TABLE {t} ADD COLUMN {f} TEXT')
                before=c.execute('SELECT sql FROM sqlite_master ORDER BY name').fetchall()
                with self.assertRaises(SchemaError): apply(c)
                self.assertEqual(c.execute('SELECT sql FROM sqlite_master ORDER BY name').fetchall(),before)
    def test_03_repeat_no_write(self):
        apply(self.c); before=self.path.read_bytes(); self.assertEqual(apply(self.c),'already-valid'); self.assertEqual(self.path.read_bytes(),before)
    def test_04_malformed_eight_columns(self):
        for t in ('LichSuCat','LichSuLayCuon'):
            for f in FIELDS: self.c.execute(f'ALTER TABLE {t} ADD COLUMN {f} '+('INTEGER NOT NULL DEFAULT 0' if f==FIELDS[0] else 'TEXT'))
        with self.assertRaises(SchemaError): apply(self.c)
    def test_05_constraints_and_valid_cycle_both_tables(self):
        apply(self.c)
        for t in ('LichSuCat','LichSuLayCuon'):
            for invalid in ("FlgXuatKho=2", "FlgXuatKho=1", "NguoiXacNhanXuat='editor'", "ThoiGianXuatKho='2026-12-12T00:00:00Z'", "GhiChuXuatKho='note'", "FlgXuatKho=1,NguoiXacNhanXuat=' ',ThoiGianXuatKho='2026-12-12T00:00:00Z'", "FlgXuatKho=1,NguoiXacNhanXuat='editor',ThoiGianXuatKho=' '", "FlgXuatKho=1,NguoiXacNhanXuat='editor',ThoiGianXuatKho='2026-12-12T00:00:00Z',GhiChuXuatKho=''", "FlgXuatKho=1,NguoiXacNhanXuat='editor',ThoiGianXuatKho='2026-12-12T00:00:00Z',GhiChuXuatKho=printf('%0510d',1)"):
                with self.subTest(t=t,invalid=invalid), self.assertRaises(sqlite3.IntegrityError): self.c.execute(f'UPDATE {t} SET {invalid} WHERE id=1')
            self.c.execute(f"UPDATE {t} SET FlgXuatKho=1,NguoiXacNhanXuat='editor',ThoiGianXuatKho='2026-12-12T00:00:00Z' WHERE id=1")
            self.assertEqual(self.c.execute(f'SELECT FlgXuatKho,NguoiXacNhanXuat FROM {t} WHERE id=1').fetchone(),(1,'editor'))
            other='LichSuLayCuon' if t=='LichSuCat' else 'LichSuCat'
            self.assertEqual(self.c.execute(f'SELECT FlgXuatKho FROM {other} WHERE id=1').fetchone(),(0,))
            self.c.execute(f'UPDATE {t} SET FlgXuatKho=0,NguoiXacNhanXuat=NULL,ThoiGianXuatKho=NULL,GhiChuXuatKho=NULL WHERE id=1')
            self.assertEqual(self.c.execute(f'SELECT {",".join(FIELDS)} FROM {t} WHERE id=1').fetchone(),(0,None,None,None))
        self.c.commit()
    def test_06_ddl_failure_rollback(self):
        broken=SQL.replace('ALTER TABLE LichSuLayCuon ADD COLUMN FlgXuatKho','ALTER TABLE MissingTable ADD COLUMN FlgXuatKho',1)
        before=self.c.execute('SELECT sql FROM sqlite_master ORDER BY name').fetchall()
        with self.assertRaises(sqlite3.OperationalError): apply(self.c, migration=broken)
        self.assertEqual(count_columns(self.c),0); self.assertFalse(self.c.in_transaction); self.assertEqual(self.c.execute('SELECT sql FROM sqlite_master ORDER BY name').fetchall(),before)
    def test_07_reject_bad_metadata_already_migrated(self):
        apply(self.c); self.c.execute('PRAGMA ignore_check_constraints=ON'); self.c.execute('UPDATE LichSuCat SET FlgXuatKho=1'); self.c.commit(); self.c.execute('PRAGMA ignore_check_constraints=OFF')
        with self.assertRaises(SchemaError): apply(self.c)
    def test_08_version_triggers(self):
        apply(self.c)
        for t in ('LichSuCat','LichSuLayCuon'):
            before=self.c.execute("SELECT GiaTri FROM B3PhienBanDuLieu WHERE Khoa='FACTORY'").fetchone()[0]
            self.c.execute(f"UPDATE {t} SET FlgXuatKho=1,NguoiXacNhanXuat='editor',ThoiGianXuatKho='2026-12-12T00:00:00Z' WHERE id=1")
            self.assertGreater(self.c.execute("SELECT GiaTri FROM B3PhienBanDuLieu WHERE Khoa='FACTORY'").fetchone()[0],before)
        self.c.rollback()
if __name__=='__main__': unittest.main(verbosity=2)
