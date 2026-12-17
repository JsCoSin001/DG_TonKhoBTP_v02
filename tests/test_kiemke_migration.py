"""Kiem tra migration cau truc kiem ke (database/Migration_KiemKe_20261217.sql) tren DB tam.
Chi dung SQLite tam dung tu fixture; khong cham database production. Khong phai test C# runtime.
"""
import sqlite3, tempfile, unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
MIGRATION = ROOT / 'database' / 'Migration_KiemKe_20261217.sql'
PREFLIGHT = ROOT / 'database' / 'KIEM_TRA_SCHEMA_KIEMKE.sql'

NEW_COLUMNS = ['LoaiNhapKho', 'KiemKeKho_ID', 'KiemKeKhoChiTiet_ID', 'MaLanXuLy']
NEW_TRIGGERS = ['TR_KK_Receipt_INSERT', 'TR_KK_Receipt_UPDATE']
NEW_INDEXES = ['UX_KK_Receipt', 'IX_KK_Nhap_TP', 'IX_KK_Cuon_Nhap', 'IX_KK_Detail_Status']
NEW_TABLES = ['KiemKeKho', 'KiemKeKhoChiTiet']
TOTAL = len(NEW_TABLES) + len(NEW_COLUMNS) + len(NEW_TRIGGERS) + len(NEW_INDEXES)  # N = 12


def read_sql(path):
    return path.read_text(encoding='utf-8-sig')


def build_pre_migration_db(path):
    """Fixture truoc migration: base-schema + B4 + ConfigApp gia + 1 phieu nhap cu."""
    c = sqlite3.connect(str(path), isolation_level=None)
    c.execute('PRAGMA foreign_keys=ON')
    c.executescript(read_sql(HERE / 'base-schema.sql'))
    c.executescript(read_sql(HERE / 'Migration_B4_20261208.sql'))
    # ConfigApp that khong co trong fixture; cot theo handoff muc 2: id PK, Ten UNIQUE, GiaTri TEXT.
    c.execute('CREATE TABLE ConfigApp(id INTEGER PRIMARY KEY, Ten TEXT UNIQUE, GiaTri TEXT)')
    c.execute("INSERT INTO ConfigApp(Ten,GiaTri) VALUES('NgayKhoa_VatTu',NULL),('AppVersion','1.0.0')")
    c.execute("INSERT INTO DanhSachMaSP(id,Ten,Ma) VALUES(1,'SP A','SPA')")
    c.execute("INSERT INTO TTThanhPham(id,DanhSachSP_ID,MaBin) VALUES(10,1,'X-LOT-123/1')")
    c.execute("INSERT INTO TTNhapKhoTP(id,TTThanhPham_ID,NgayNhapKho,TenSP,TongChieuDai,NguoiLam) "
              "VALUES(100,10,'2026-12-01','SP A',1000,'qa')")
    c.execute("INSERT INTO TTCuonDay(id,ThongTinNhapKho_ID,SoCuon,ChieuDai_1cuon) VALUES(200,100,5,200)")
    return c


def schema_snapshot(c):
    """Toan bo sqlite_master + so dong tung bang, de so sanh 'DB khong doi'."""
    master = c.execute('SELECT type,name,tbl_name,sql FROM sqlite_master ORDER BY type,name').fetchall()
    counts = {}
    for (name,) in c.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'").fetchall():
        counts[name] = c.execute(f'SELECT COUNT(*) FROM "{name}"').fetchone()[0]
    return master, counts


def names(c, typ):
    return {r[0]: r[1] for r in c.execute("SELECT name,sql FROM sqlite_master WHERE type=? AND name NOT LIKE 'sqlite_%'", (typ,))}


class KiemKeMigrationBase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name) / 'kiemke_test.db'
        self.c = build_pre_migration_db(self.path)
        self.addCleanup(self.c.close)

    def apply(self, c=None):
        c = c or self.c
        c.executescript(read_sql(MIGRATION))

    def preflight(self):
        return self.c.execute(read_sql(PREFLIGHT)).fetchone()[0]

    # --- dung du lieu mau cho test rang buoc ---
    def make_session(self, ma_dot='KK-001', trang_thai='DANG_KIEM_KE'):
        cur = self.c.execute(
            "INSERT INTO KiemKeKho(MaDot,NgayKiemKe,TrangThai,NguoiTao_ID,NguoiTao) VALUES(?,?,?,?,?)",
            (ma_dot, '2026-12-17', trang_thai, 1, 'qa'))
        return cur.lastrowid

    def make_detail(self, kk_id, khoa='CHAN:1:LOT-123:200'):
        cur = self.c.execute(
            "INSERT INTO KiemKeKhoChiTiet(KiemKeKho_ID,LoaiDoiTuong,KhoaDoiTuong) VALUES(?,?,?)",
            (kk_id, 'CUON_CHAN', khoa))
        return cur.lastrowid

    def insert_receipt(self, loai, kk=None, ct=None, ma=None, rid=None):
        return self.c.execute(
            "INSERT INTO TTNhapKhoTP(id,TTThanhPham_ID,NgayNhapKho,TongChieuDai,LoaiNhapKho,KiemKeKho_ID,KiemKeKhoChiTiet_ID,MaLanXuLy) "
            "VALUES(?,?,?,?,?,?,?,?)", (rid, 10, '2026-12-17', -800, loai, kk, ct, ma))


class TestPreflight(KiemKeMigrationBase):
    def test_preflight_reports_zero_before_and_all_after(self):
        self.assertEqual(self.preflight(), f'0/{TOTAL}')
        self.apply()
        self.assertEqual(self.preflight(), f'{TOTAL}/{TOTAL}')

    def test_preflight_reports_partial(self):
        self.c.execute('ALTER TABLE TTNhapKhoTP ADD COLUMN LoaiNhapKho TEXT')
        got = self.preflight()
        have, need = (int(x) for x in got.split('/'))
        self.assertEqual(need, TOTAL)
        self.assertTrue(1 <= have <= TOTAL - 1, got)


class TestApply(KiemKeMigrationBase):
    def test_apply_ok_and_integrity(self):
        triggers_before, indexes_before = names(self.c, 'trigger'), names(self.c, 'index')
        self.apply()
        self.assertEqual(self.c.execute('PRAGMA foreign_key_check').fetchall(), [])
        self.assertEqual(self.c.execute('PRAGMA integrity_check').fetchone()[0], 'ok')
        triggers_after, indexes_after = names(self.c, 'trigger'), names(self.c, 'index')
        # Doi tuong cu con nguyen ven (ten + SQL), chi them dung cac doi tuong moi.
        for n, s in triggers_before.items():
            self.assertEqual(triggers_after.get(n), s, 'trigger cu bi doi: ' + n)
        for n, s in indexes_before.items():
            self.assertEqual(indexes_after.get(n), s, 'index cu bi doi: ' + n)
        self.assertEqual(set(triggers_after) - set(triggers_before), set(NEW_TRIGGERS))
        self.assertEqual(set(indexes_after) - set(indexes_before), set(NEW_INDEXES))
        # Phieu cu con nguyen va nhan SAN_XUAT mac dinh.
        row = self.c.execute('SELECT TongChieuDai,NguoiLam,LoaiNhapKho,KiemKeKho_ID,KiemKeKhoChiTiet_ID,MaLanXuLy '
                             'FROM TTNhapKhoTP WHERE id=100').fetchone()
        self.assertEqual(row, (1000, 'qa', 'SAN_XUAT', None, None, None))
        self.assertEqual(self.c.execute('SELECT COUNT(*) FROM TTCuonDay').fetchone()[0], 1)

    def test_new_tables_empty_and_columns_typed(self):
        self.apply()
        for t in NEW_TABLES:
            self.assertEqual(self.c.execute(f'SELECT COUNT(*) FROM {t}').fetchone()[0], 0)
        cols = {r[1]: r for r in self.c.execute("PRAGMA table_info('TTNhapKhoTP')")}
        self.assertEqual(cols['LoaiNhapKho'][2], 'TEXT')
        self.assertEqual(cols['LoaiNhapKho'][3], 1)            # NOT NULL
        self.assertEqual(cols['LoaiNhapKho'][4], "'SAN_XUAT'")  # DEFAULT
        for n in ('KiemKeKho_ID', 'KiemKeKhoChiTiet_ID'):
            self.assertEqual((cols[n][2], cols[n][3]), ('INTEGER', 0))
        self.assertEqual((cols['MaLanXuLy'][2], cols['MaLanXuLy'][3]), ('TEXT', 0))

    def test_config_flag_inserted_false(self):
        self.apply()
        self.assertEqual(self.c.execute("SELECT GiaTri FROM ConfigApp WHERE Ten='KiemKeKho'").fetchall(), [('false',)])
        # Cac dong cu giu nguyen.
        self.assertEqual(self.c.execute("SELECT GiaTri FROM ConfigApp WHERE Ten='AppVersion'").fetchone()[0], '1.0.0')

    def test_config_flag_existing_row_is_kept(self):
        self.c.execute("INSERT INTO ConfigApp(Ten,GiaTri) VALUES('KiemKeKho','true')")
        # Dong co san khong chan migration va khong bi ghi de.
        self.apply()
        self.assertEqual(self.c.execute("SELECT GiaTri FROM ConfigApp WHERE Ten='KiemKeKho'").fetchall(), [('true',)])

    def test_loainhapkho_check_rejects_unknown(self):
        self.apply()
        with self.assertRaises(sqlite3.IntegrityError):
            self.insert_receipt('X', rid=101)
        for ok in ('SAN_XUAT', 'TON_DAU'):
            self.insert_receipt(ok, rid=None)
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute("UPDATE TTNhapKhoTP SET LoaiNhapKho='X' WHERE id=100")
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute("UPDATE TTNhapKhoTP SET LoaiNhapKho=NULL WHERE id=100")

    def test_kiemke_requires_three_links(self):
        self.apply()
        kk = self.make_session()
        ct = self.make_detail(kk)
        for args in [dict(kk=None, ct=ct, ma='L1'), dict(kk=kk, ct=None, ma='L1'), dict(kk=kk, ct=ct, ma=None),
                     dict(kk=None, ct=None, ma=None)]:
            with self.subTest(args=args), self.assertRaisesRegex(sqlite3.IntegrityError, 'KK_RECEIPT_LINK'):
                self.insert_receipt('KIEM_KE', **args)
        # Chi tiet thuoc dot khac cung bi tu choi.
        kk2 = self.make_session('KK-002', 'HUY')
        with self.assertRaisesRegex(sqlite3.IntegrityError, 'KK_RECEIPT_LINK'):
            self.insert_receipt('KIEM_KE', kk=kk2, ct=ct, ma='L1')
        # Du ba cot -> duoc.
        self.insert_receipt('KIEM_KE', kk=kk, ct=ct, ma='L1', rid=300)
        self.assertEqual(self.c.execute("SELECT LoaiNhapKho FROM TTNhapKhoTP WHERE id=300").fetchone()[0], 'KIEM_KE')
        # UPDATE: doi phieu thuong thanh KIEM_KE khi thieu lien ket -> loi; day du -> duoc.
        with self.assertRaisesRegex(sqlite3.IntegrityError, 'KK_RECEIPT_LINK'):
            self.c.execute("UPDATE TTNhapKhoTP SET LoaiNhapKho='KIEM_KE' WHERE id=100")
        # Xoa lien ket cua phieu KIEM_KE dang co -> loi.
        with self.assertRaisesRegex(sqlite3.IntegrityError, 'KK_RECEIPT_LINK'):
            self.c.execute("UPDATE TTNhapKhoTP SET MaLanXuLy=NULL WHERE id=300")
        self.c.execute("UPDATE TTNhapKhoTP SET LoaiNhapKho='KIEM_KE',KiemKeKho_ID=?,KiemKeKhoChiTiet_ID=?,MaLanXuLy='L9' WHERE id=100", (kk, ct))

    def test_unique_line_and_attempt_only_for_kiemke(self):
        self.apply()
        kk = self.make_session()
        ct = self.make_detail(kk)
        ct2 = self.make_detail(kk, 'CHAN:1:LOT-123:300')
        self.insert_receipt('KIEM_KE', kk=kk, ct=ct, ma='L1')
        with self.assertRaises(sqlite3.IntegrityError):
            self.insert_receipt('KIEM_KE', kk=kk, ct=ct, ma='L1')
        # Cung dong, lan xu ly khac -> duoc; khac dong cung ma lan -> duoc.
        self.insert_receipt('KIEM_KE', kk=kk, ct=ct, ma='L2')
        self.insert_receipt('KIEM_KE', kk=kk, ct=ct2, ma='L1')
        # Nhieu phieu SAN_XUAT cung NULL -> duoc; cung gia tri khong NULL nhung khong phai KIEM_KE -> duoc (index co dieu kien).
        for _ in range(3):
            self.insert_receipt('SAN_XUAT')
        self.insert_receipt('SAN_XUAT', kk=kk, ct=ct, ma='L1')
        self.insert_receipt('SAN_XUAT', kk=kk, ct=ct, ma='L1')

    def test_detail_unique_per_session(self):
        self.apply()
        kk = self.make_session()
        ct = self.make_detail(kk, 'K1')
        with self.assertRaises(sqlite3.IntegrityError):
            self.make_detail(kk, 'K1')
        kk2 = self.make_session('KK-002', 'DA_DUYET')
        self.make_detail(kk2, 'K1')  # cung khoa o dot khac -> duoc
        # RESTRICT: khong xoa dot con dong chi tiet.
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute('DELETE FROM KiemKeKho WHERE id=?', (kk,))
        self.assertIsNotNone(ct)
        # MaDot trung / TrangThai la.
        with self.assertRaises(sqlite3.IntegrityError):
            self.make_session('KK-001')
        with self.assertRaises(sqlite3.IntegrityError):
            self.make_session('KK-003', 'KHAC')
        # Cac CHECK cua dong chi tiet.
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute("INSERT INTO KiemKeKhoChiTiet(KiemKeKho_ID,LoaiDoiTuong,KhoaDoiTuong) VALUES(?,?,?)", (kk, 'LA', 'K2'))
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute("INSERT INTO KiemKeKhoChiTiet(KiemKeKho_ID,LoaiDoiTuong,KhoaDoiTuong,SoLuongThucTe) VALUES(?,?,?,?)", (kk, 'CUON_CHAN', 'K3', -1))
        with self.assertRaises(sqlite3.IntegrityError):
            self.c.execute("INSERT INTO KiemKeKhoChiTiet(KiemKeKho_ID,LoaiDoiTuong,KhoaDoiTuong,TrangThaiApDung) VALUES(?,?,?,?)", (kk, 'CUON_CHAN', 'K4', 'LA'))
        with self.assertRaises(sqlite3.IntegrityError):  # FK dot khong ton tai
            self.make_detail(9999, 'K5')
        # Gia tri mac dinh.
        row = self.c.execute("SELECT TrangThaiKiemDem,TrangThaiApDung,QrDaQuetJson,DuLieuNguonJson,CanhBaoJson,PhienBan "
                             "FROM KiemKeKhoChiTiet WHERE id=?", (ct,)).fetchone()
        self.assertEqual(row, ('CHUA_KIEM', 'CHO_DUYET', '[]', '{}', '[]', 0))


class TestAtomicity(KiemKeMigrationBase):
    def _rollback_open(self):
        if self.c.in_transaction:
            self.c.execute('ROLLBACK')

    def test_second_apply_fails_and_rolls_back(self):
        self.apply()
        before = schema_snapshot(self.c)
        with self.assertRaises(sqlite3.Error):
            self.apply()
        self._rollback_open()
        self.assertEqual(schema_snapshot(self.c), before)

    def test_late_failure_rolls_back_everything(self):
        # Co tinh chiem ten index o cuoi migration: moi lenh truoc do da chay roi moi loi -> phai quay lui het.
        self.c.execute('CREATE INDEX IX_KK_Cuon_Nhap ON TTCuonDay(SoCuon)')
        before = schema_snapshot(self.c)
        with self.assertRaises(sqlite3.Error):
            self.apply()
        self._rollback_open()
        self.assertEqual(schema_snapshot(self.c), before)
        self.assertEqual(self.c.execute("SELECT COUNT(*) FROM ConfigApp WHERE Ten='KiemKeKho'").fetchone()[0], 0)
        self.assertEqual(self.preflight(), f'1/{TOTAL}')  # chi con index gia chiem ten


if __name__ == '__main__':
    unittest.main(verbosity=2)
