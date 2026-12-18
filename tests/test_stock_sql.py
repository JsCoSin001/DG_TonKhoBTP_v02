"""Execute SQL embedded in the actual BC_TonKho_DB.cs, not a reimplementation.
Python validates SQLite query results only; C# model/aggregation/UI still require Windows.
"""
import argparse, re, sqlite3, unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
REL = 'DG_TonKhoBTP_v02/Database/Kho/TonKho/BC_TonKho_DB.cs'
SOURCE = HERE.parent / REL

def query(name, source=None):
    text = (source or SOURCE).read_text(encoding='utf-8-sig')
    # These constants are C# verbatim string literals and named constant fragments.
    # A fragment named Class.Name (e.g. TonKhoCoDau.GiaTriHieuLucCatSql) is read from Class.cs in the same folder.
    pattern = r'\bconst string '+re.escape(name)+r'\s*=\s*((?:@"(?:[^"]|"")*"|\w+(?:\.\w+)?|\s|\+)+);'
    m = re.search(pattern, text)
    if not m: raise AssertionError('missing SQL constant '+name)
    parts = re.findall(r'@"((?:[^"]|"")*)"|(\w+(?:\.\w+)?)', m.group(1))
    def ref_sql(ref):
        if '.' not in ref: return query(ref, source)
        cls, const = ref.split('.')
        return query(const, (source or SOURCE).parent / (cls + '.cs'))
    return ''.join(ref_sql(ref) if ref else literal.replace('""','"') for literal,ref in parts)

def fixture():
    c = sqlite3.connect(':memory:')
    c.executescript((HERE/'base-schema.sql').read_text())
    c.execute('ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT')
    c.executescript((HERE/'Migration_B4_20261208.sql').read_text())
    # B5 reads LoaiNhapKho (kiem ke 2026-12-17): apply the kiem ke migration; ConfigApp is its precondition.
    c.execute('CREATE TABLE IF NOT EXISTS ConfigApp(id INTEGER PRIMARY KEY, Ten TEXT UNIQUE, GiaTri TEXT)')
    c.executescript((HERE.parent/'database'/'Migration_KiemKe_20261217.sql').read_text(encoding='utf-8-sig'))
    c.executescript((HERE/'stock-fixture.sql').read_text())
    return c

def flag(c, table, val, id=1):
    c.execute(f'UPDATE {table} SET FlgXuatKho=?, NguoiXacNhanXuat=?, ThoiGianXuatKho=?, GhiChuXuatKho=NULL WHERE id=?', (val,'qa' if val else None,'2026-12-12T00:00:00Z' if val else None,id))

def second_cut(c, length=100, kind='CUON_LE'):
    c.execute('INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(61,50,?)',(length,))
    c.execute('INSERT INTO LichSuCat(id,KeHoachCatChiTiet_ID,TonCuonLe_ID,LoaiNguon,ChieuDaiCat,SoDauTruoc,SoCuoiTruoc,SoDauCat,SoCuoiCat,SoDauSau,SoCuoiSau,HeSoChieu,MaQuetThucTe,NguoiThucHien) VALUES(2,61,70,?,?,0,300,?,300,0,?,-1,\'QR-B\',\'qa\')',(kind,length,300-length,300-length))
    c.execute('UPDATE TonCuonLe SET SoCuoi=?, TrangThai=? WHERE id=70',(300-length,'HET' if length==300 else 'ACTIVE'))

class StockSQL(unittest.TestCase):
    def setUp(self): self.c=fixture()
    def tearDown(self): self.c.close()
    def rows(self,name): return self.c.execute(query(name),{'productId':1}).fetchall()
    def stock(self):
        w=self.rows('WholeSql')[0]; p=self.rows('PartialSql')[0]
        a=self.rows('sqlCuon')[0]; b=self.rows('sqlLe')[0]
        # Require appended numeric columns rather than silently treating a missing field as 0.
        self.assertGreaterEqual(len(w),12,'WholeSql must return waiting metres and duplicate conversion count')
        self.assertGreaterEqual(len(p),15,'PartialSql must return waiting metres')
        self.assertGreaterEqual(len(a),13,'sqlCuon must return waiting metres and duplicate conversion count')
        self.assertGreaterEqual(len(b),20,'sqlLe must return waiting metres')
        search=((w[7]-w[8]-w[9])*w[6]+abs(p[2]-p[1]),w[10]+p[14])
        report=((a[5]-a[8]-a[9])*a[6]+abs(b[6]-b[5]),a[11]+b[19])
        self.assertEqual(search,report,'search and full report SQL disagree')
        self.assertEqual(w[11],a[12])
        return search[0],search[1],sum(search)
    def test_a1_two_reels_take_cut_export_cancel(self):
        self.assertEqual(self.stock(),(300,700,1000))
        flag(self.c,'LichSuLayCuon',1); self.assertEqual(self.stock(),(300,200,500))
        flag(self.c,'LichSuCat',1); self.assertEqual(self.stock(),(300,0,300))
        flag(self.c,'LichSuCat',0); self.assertEqual(self.stock(),(300,200,500))
    def test_a2_multiple_cuts_and_reservations(self):
        second_cut(self.c)
        self.c.executemany('INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(?,50,?)',[(62,40),(63,60)])
        self.assertEqual(self.stock(),(200,800,1000))
        self.assertEqual(self.rows('ReservePartialSql'),[(70,100)])
        flag(self.c,'LichSuCat',1); self.assertEqual(self.stock(),(200,600,800))
        self.assertEqual(self.rows('ReservePartialSql'),[(70,100)])
    def test_a2_duplicate_conversion_count(self):
        # Deliberately inconsistent legacy history; count one physical reel and expose anomaly.
        second_cut(self.c,kind='CUON_CHAN')
        self.assertEqual(self.stock(),(200,800,1000))
        self.assertEqual(self.rows('WholeSql')[0][11],1)
        self.assertEqual(self.rows('sqlCuon')[0][12],1)
    def test_a2_exhausted_partial_waits(self):
        second_cut(self.c,300)
        flag(self.c,'LichSuLayCuon',1); flag(self.c,'LichSuCat',1,id=2)
        self.assertEqual(self.stock(),(0,200,200))
        self.assertEqual(self.rows('PartialSql')[0][14],200)
        flag(self.c,'LichSuCat',1)
        self.assertEqual(self.stock(),(0,0,0))
    def test_a3_direct_reel_1000(self):
        # Use one direct partial reel. No whole or TAKE. 100 and 200 cuts, first exported.
        self.c.execute('DELETE FROM LichSuLayCuon'); self.c.execute('DELETE FROM LichSuCat'); self.c.execute('DELETE FROM KeHoachCatChiTiet')
        self.c.execute('UPDATE TTCuonDay SET SoCuon=1, ChieuDai_1cuon=1000, SoDau=0,SoCuoi=1000 WHERE id=30')
        self.c.execute('UPDATE KeHoachCatNhom SET QuyCachCuonChan_ID=NULL WHERE id=50')
        self.c.execute('UPDATE KeHoachHangQuyCachCuonChan SET SoLuongCuonCanLay=0')
        self.c.execute('UPDATE TonCuonLe SET SoCuoi=700 WHERE id=70')
        for i,length,old,new in [(1,100,1000,900),(2,200,900,700)]:
            self.c.execute('INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(?,50,?)',(60+i,length))
            self.c.execute("INSERT INTO LichSuCat(id,KeHoachCatChiTiet_ID,TonCuonLe_ID,LoaiNguon,ChieuDaiCat,SoDauTruoc,SoCuoiTruoc,SoDauCat,SoCuoiCat,SoDauSau,SoCuoiSau,HeSoChieu,MaQuetThucTe,NguoiThucHien) VALUES(?,?,70,'CUON_LE',?,0,?,?,?,0,?,-1,'QR','qa')",(i,60+i,length,old,new,old,new))
        self.c.execute('INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(63,50,200)')
        flag(self.c,'LichSuCat',1)
        p=self.rows('PartialSql')[0]; b=self.rows('sqlLe')[0]; reserve=self.rows('ReservePartialSql')[0][1]
        self.assertGreaterEqual(len(p),15,'PartialSql must return waiting metres')
        self.assertGreaterEqual(len(b),20,'sqlLe must return waiting metres')
        self.assertEqual((abs(p[2]-p[1]),p[14],abs(p[2]-p[1])+p[14],reserve,abs(p[2]-p[1])-reserve),(700,200,900,200,500))
        self.assertEqual(b[19],200)
        self.assertEqual(self.rows('WholeSql'),[])
    def test_a4_legacy_take_qty_and_same_id(self):
        self.c.execute('UPDATE TTCuonDay SET SoCuon=3 WHERE id=30')
        self.c.execute('UPDATE LichSuLayCuon SET SoLuong=2 WHERE id=1')
        self.assertEqual(self.stock(),(300,1200,1500))
        flag(self.c,'LichSuCat',1); self.assertEqual(self.stock(),(300,1000,1300))
        flag(self.c,'LichSuLayCuon',1); self.assertEqual(self.stock(),(300,0,300))
    def test_a5_negative_source_not_hidden_by_sql(self):
        self.c.execute('UPDATE TTCuonDay SET SoCuon=1 WHERE id=30')
        self.assertEqual(self.stock(),(-200,700,500))
    def test_detail_history_keeps_type_and_export_metadata(self):
        # CUT and TAKE intentionally share id=1, but the export fields differ.
        flag(self.c,'LichSuLayCuon',1)
        cuts=self.rows('CutHistorySql'); takes=self.rows('TakeHistorySql')
        self.assertEqual(len(cuts),1); self.assertEqual(len(takes),1)
        self.assertEqual((cuts[0][0],cuts[0][1],cuts[0][8],cuts[0][15],cuts[0][16],cuts[0][17]),(1,70,200,0,None,None))
        self.assertEqual((takes[0][0],takes[0][1],takes[0][3],takes[0][4],takes[0][8],takes[0][9],takes[0][10]),(1,30,1,500,1,'qa','2026-12-12T00:00:00Z'))
        flag(self.c,'LichSuLayCuon',0); flag(self.c,'LichSuCat',1)
        self.assertEqual(self.rows('CutHistorySql')[0][15],1)
        self.assertEqual(self.rows('TakeHistorySql')[0][8],0)
    def test_missing_schema_fails_closed(self):
        c=sqlite3.connect(':memory:'); self.addCleanup(c.close)
        c.executescript((HERE/'base-schema.sql').read_text()); c.execute('ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT')
        # Kiem ke tables present (waiting-export reads KiemKeKhoChiTiet; SQLite reports a missing table before a
        # missing column), B4 columns absent: the B4 schema gap must still surface as FlgXuatKho.
        c.execute('CREATE TABLE IF NOT EXISTS ConfigApp(id INTEGER PRIMARY KEY, Ten TEXT UNIQUE, GiaTri TEXT)')
        c.executescript((HERE.parent/'database'/'Migration_KiemKe_20261217.sql').read_text(encoding='utf-8-sig'))
        for name in ['WholeSql','PartialSql','sqlCuon','sqlLe']:
            with self.subTest(name=name), self.assertRaisesRegex(sqlite3.OperationalError,'FlgXuatKho'):
                c.execute(query(name),{'productId':1}).fetchall()

if __name__=='__main__':
    parser=argparse.ArgumentParser(); parser.add_argument('--source',type=Path,default=SOURCE); args=parser.parse_args(); SOURCE=args.source
    unittest.main(argv=[__file__],verbosity=2)
