"""Migration B4 test-only runner. Requires an isolated database copy."""
from pathlib import Path
import re, sqlite3
SQL=(Path(__file__).resolve().parents[1]/'database/Migration_B4_20261208.sql').read_text(encoding='utf-8')
TABLES=('LichSuCat','LichSuLayCuon')
FIELDS=('FlgXuatKho','NguoiXacNhanXuat','ThoiGianXuatKho','GhiChuXuatKho')
class SchemaError(ValueError): pass

def count_columns(conn):
    return sum(r[1].casefold() in {f.casefold() for f in FIELDS} for t in TABLES for r in conn.execute(f'PRAGMA table_info({t})'))

def normalized(s):
    return re.sub(r'\s+', '', s)

def verify(conn):
    for t in TABLES:
        cols={r[1]:r for r in conn.execute(f'PRAGMA table_info({t})')}
        for f in FIELDS:
            expected=('INTEGER',1,'0') if f==FIELDS[0] else ('TEXT',0,None)
            if f not in cols or (cols[f][2].upper(),cols[f][3],cols[f][4])!=expected:
                raise SchemaError(f'{t}.{f}: incompatible type/default/nullability')
        ddl=conn.execute('SELECT sql FROM sqlite_master WHERE type=\'table\' AND name=?',(t,)).fetchone()[0]
        # Conservative verification: require the actual approved column definitions,
        # not just matching column names or merely nonempty CHECK expressions.
        for part in re.findall(r'ALTER TABLE '+t+r' ADD COLUMN ([^;]+);',SQL):
            if normalized(part) not in normalized(ddl):
                raise SchemaError(f'{t}: missing approved constraint or column definition: {part.split()[0]}')
    if conn.execute('PRAGMA integrity_check').fetchall()!=[('ok',)]:
        raise SchemaError('integrity_check failed (including CHECK constraints)')
    if conn.execute('PRAGMA foreign_key_check').fetchone() is not None:
        raise SchemaError('foreign_key_check failed')

def apply(conn,migration=SQL):
    if conn.in_transaction: raise SchemaError('Finish existing transaction before migration')
    for t in TABLES:
        if not conn.execute('PRAGMA table_info('+t+')').fetchall(): raise SchemaError(f'missing table {t}')
    n=count_columns(conn)
    if n==8:
        verify(conn); return 'already-valid'
    if n!=0: raise SchemaError(f'partial schema: {n}/8; stop')
    if conn.execute('PRAGMA integrity_check').fetchall()!=[('ok',)]: raise SchemaError('pre-migration integrity_check failed')
    if conn.execute('PRAGMA foreign_key_check').fetchone() is not None: raise SchemaError('pre-migration foreign_key_check failed')
    try:
        conn.executescript(migration)
    except sqlite3.Error:
        if conn.in_transaction: conn.rollback()
        raise
    verify(conn)
    return 'applied'
