<?php
namespace Tests\Support;
use App\Models\User;
use Illuminate\Support\Facades\DB;
trait CreatesReconciliationFlow
{
    use CreatesFactoryFlowSchema;
    protected function seedReconciliationFlow(): void
    {
        $this->createFactoryFlowSchema();
        DB::table('users')->insert(['user_id'=>1,'username'=>'worker','password_hash'=>'x','is_active'=>1]);
        DB::table('DanhSachMaSP')->insert(['id'=>1,'Ten'=>'Wire','Ma'=>'WIRE']);
        DB::table('TTThanhPham')->insert(['id'=>10,'DanhSachSP_ID'=>1,'MaBin'=>'E7-MB001/4-01-00','NhapKho'=>1,'Temp'=>0]);
        DB::table('TTNhapKhoTP')->insert(['id'=>20,'TTThanhPham_ID'=>10,'NgayNhapKho'=>'2026-11-20']);
        DB::table('TTCuonDay')->insert([
            ['id'=>30,'ThongTinNhapKho_ID'=>20,'SoCuon'=>2,'ChieuDai_1cuon'=>500,'SoDau'=>null,'SoCuoi'=>null],
            ['id'=>31,'ThongTinNhapKho_ID'=>20,'SoCuon'=>1,'ChieuDai_1cuon'=>500,'SoDau'=>0,'SoCuoi'=>500],
        ]);
        DB::table('TonCuonLe')->insert(['id'=>70,'MaCuon'=>'LE-001','TTThanhPham_ID'=>10,'TTCuonDay_ID'=>31,'SoDau'=>0,'SoCuoi'=>330,'TrangThai'=>'ACTIVE']);
        DB::table('KeHoach')->insert(['id'=>1,'MaKeHoach'=>'KH-TEST','NgayKeHoach'=>'2026-11-20','Users_id'=>1,'TrangThai'=>'ACTIVE']);
        DB::table('KeHoachHang')->insert(['id'=>40,'KeHoach_ID'=>1,'DanhSachMaSP_ID'=>1]);
        DB::table('KeHoachHangQuyCachCuonChan')->insert(['id'=>80,'KeHoachHang_ID'=>40,'ChieuDai1Cuon'=>500,'SoLuongCuonCanLay'=>0]);
        DB::table('KeHoachCatNhom')->insert([
            ['id'=>50,'KeHoachHang_ID'=>40,'TonCuonLe_ID'=>70,'QuyCachCuonChan_ID'=>null],
            ['id'=>51,'KeHoachHang_ID'=>40,'TonCuonLe_ID'=>null,'QuyCachCuonChan_ID'=>80],
        ]);
        DB::table('KeHoachCatChiTiet')->insert([
            ['id'=>60,'KeHoachCatNhom_ID'=>50,'ChieuDaiCanCat'=>100],['id'=>61,'KeHoachCatNhom_ID'=>50,'ChieuDaiCanCat'=>50],
            ['id'=>62,'KeHoachCatNhom_ID'=>51,'ChieuDaiCanCat'=>100],['id'=>63,'KeHoachCatNhom_ID'=>51,'ChieuDaiCanCat'=>50],
        ]);
        $this->actingAs(User::query()->findOrFail(1));
    }
    protected function partialPayload(array $extra=[]): array
    {
        return array_replace(['raw_qr'=>'LE-001','ke_hoach_id'=>1,'ke_hoach_hang_id'=>40,'group_id'=>50,'detail_id'=>60,
            'operation_token'=>'11111111-1111-4111-8111-111111111111'],$extra);
    }
}
