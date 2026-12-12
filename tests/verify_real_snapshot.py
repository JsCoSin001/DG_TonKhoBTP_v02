"""Read-only cross-check of candidate SQL versus independent table sums.
Not a C# or UI acceptance test. Does not open the company database for writing.
"""
import argparse, collections, hashlib, json, sqlite3
from pathlib import Path
from test_stock_sql import query

def sha(path):
    return hashlib.file_digest(path.open('rb'), 'sha256').hexdigest()

def main():
    parser=argparse.ArgumentParser(); parser.add_argument('database',type=Path); parser.add_argument('--json',type=Path); args=parser.parse_args()
    path=args.database.resolve(); before=sha(path)
    c=sqlite3.connect(path.as_uri()+'?mode=ro',uri=True); c.execute('PRAGMA query_only=ON')
    try:
        assert c.execute('PRAGMA integrity_check').fetchall()==[('ok',)]
        assert not c.execute('PRAGMA foreign_key_check').fetchall()
        a=c.execute(query('sqlCuon')).fetchall(); b=c.execute(query('sqlLe')).fetchall()
        assert len({r[4] for r in a})==len(a)
        assert len({r[0] for r in b})==len(b)
        # Independently accumulate source maps and each history separately.
        taken=collections.defaultdict(int); wait_take=collections.defaultdict(int); cuts=collections.defaultdict(int); converted=collections.defaultdict(set)
        for reel,qty,flag in c.execute('SELECT TTCuonDay_ID,SoLuong,FlgXuatKho FROM LichSuLayCuon'):
            taken[reel]+=qty
            if not flag: wait_take[reel]+=qty
        whole_sources={r[4] for r in a if (r[5] or 0)>0}
        for reel, source in c.execute('''SELECT l.id, l.TTCuonDay_ID FROM TonCuonLe l
            JOIN TTCuonDay d ON d.id=l.TTCuonDay_ID
            JOIN TTNhapKhoTP n ON n.id=d.ThongTinNhapKho_ID AND n.TTThanhPham_ID=l.TTThanhPham_ID'''):
            if source in whole_sources: converted[source].add(reel)
        for reel,length,kind,flag in c.execute('SELECT TonCuonLe_ID,ChieuDaiCat,LoaiNguon,FlgXuatKho FROM LichSuCat'):
            if not flag: cuts[reel]+=length
        for r in a:
            assert r[8]==taken[r[4]] and r[9]==len(converted[r[4]]) and r[11]==wait_take[r[4]]*(r[6] or 0),(r[4],r)
        for r in b: assert r[19]==cuts[r[0]],r[0]
        whole_by_id={r[4]:r for r in a}; partial_by_id={r[0]:r for r in b}
        products=sorted({r[0] for r in a}|{r[1] for r in b})
        matched_whole=set(); matched_partial=set()
        for product in products:
            for r in c.execute(query('WholeSql'),{'productId':product}):
                x=whole_by_id[r[0]]; assert (r[7],r[8],r[9],r[10],r[11])==((x[5] or 0),x[8],x[9],x[11],x[12]),r[0]; matched_whole.add(r[0])
            for r in c.execute(query('PartialSql'),{'productId':product}):
                x=partial_by_id[r[0]]; assert (r[1],r[2],r[14])==(x[5],x[6],x[19]),r[0]; matched_partial.add(r[0])
        # Report discrepancies rather than ignoring a row from a broken lineage.
        assert matched_whole==set(whole_by_id)
        assert matched_partial==set(partial_by_id)
        pending_whole=c.execute(query('sqlDatCuon')).fetchall(); pending_partial=c.execute(query('sqlDatLe'),{'cuonId':None}).fetchall()
        # Existing C# conversion rounds the number of reels; on this snapshot the data are integral.
        assert all(r[9]==int(r[9]) for r in pending_whole)
        whole_reserved=sum(r[9]*r[1] for r in pending_whole if r[9]>0 and r[1]>0)
        partial_reserved=sum(r[2] for r in pending_partial)
        whole_source=sum(((r[5] or 0)-r[8]-r[9])*(r[6] or 0) for r in a)
        partial_source=sum(abs(r[6]-r[5]) for r in b if r[5] is not None and r[6] is not None)
        whole_wait=sum(r[11] for r in a); partial_wait=sum(r[19] for r in b)
        assert whole_wait==sum(wait_take[k]*(whole_by_id[k][6] or 0) for k in wait_take)
        assert partial_wait==sum(cuts.values())
        details_cut=c.execute(query('CutHistorySql')).fetchall(); details_take=c.execute(query('TakeHistorySql')).fetchall()
        result={'source_sha256':before,'integrity':'ok','fk_violations':0,'products':len(products),'whole_source_rows':len(a),'partial_source_rows':len(b),'matched_search_whole':len(matched_whole),'matched_search_partial':len(matched_partial),'whole':{'source_m':whole_source,'waiting_m':whole_wait,'reserved_m':whole_reserved},'partial':{'source_m':partial_source,'waiting_m':partial_wait,'reserved_m':partial_reserved},'total':{'source_m':whole_source+partial_source,'waiting_m':whole_wait+partial_wait,'inventory_m':whole_source+partial_source+whole_wait+partial_wait,'reserved_m':whole_reserved+partial_reserved,'available_m':whole_source+partial_source-whole_reserved-partial_reserved},'het_with_waiting_count':sum(1 for r in b if r[7]=='HET' and r[19]>0),'het_with_waiting_m':sum(r[19] for r in b if r[7]=='HET'),'cut_detail_rows':len(details_cut),'take_detail_rows':len(details_take),'duplicate_conversion_count':sum(r[12] for r in a),'invalid_lineage_partial_count':sum(1 for r in b if r[9] is None or r[10] is None or r[11]!=r[12] or r[16]!=1 or r[17]!=0)}
    finally: c.close()
    result['source_unchanged']=sha(path)==before; assert result['source_unchanged']
    content=json.dumps(result,indent=2,ensure_ascii=False); print(content)
    if args.json: args.json.write_text(content+'\n',encoding='utf-8')

if __name__=='__main__': main()
