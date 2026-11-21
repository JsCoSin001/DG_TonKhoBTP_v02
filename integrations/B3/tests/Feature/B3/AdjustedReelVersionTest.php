<?php
namespace Tests\Feature\B3;

use Illuminate\Support\Facades\DB;
use Tests\Support\CreatesReconciliationFlow;
use Tests\TestCase;

class AdjustedReelVersionTest extends TestCase
{
    use CreatesReconciliationFlow;

    public function test_versionless_cut_cannot_cross_a_b2_numbering_aba_and_recovery_still_works(): void
    {
        $this->seedReconciliationFlow();
        $payload=$this->partialPayload(['end_value'=>330,'direction'=>1]);
        $batch='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
        DB::table('B2DieuChinhLanLuu')->insert(['MaLanLuu'=>$batch,'DauVanTayYeuCau'=>'test',
            'KeHoach_ID'=>1,'NguoiSua_ID'=>1,'NguoiSua'=>'worker','KetQuaJson'=>'{}']);
        foreach([[100,430],[0,330]] as [$start,$end]){
            DB::table('B2DieuChinhSuKien')->insert(['MaLanLuu'=>$batch,'Loai'=>'DOI_MOC','DoiTuong'=>'REEL',
                'DoiTuong_ID'=>70,'LyDo'=>'MARKERS','TruocJson'=>'{}','SauJson'=>'{}']);
            DB::table('TonCuonLe')->where('id',70)->update(['SoDau'=>$start,'SoCuoi'=>$end]);
        }
        $this->postJson('/api/b3/execute/cut',$payload)->assertStatus(409)->assertJsonPath('error_code','SOURCE_STATE_CHANGED');
        $this->assertSame(0,DB::table('LichSuCat')->count());
        $query=http_build_query(['raw_qr'=>'LE-001','ke_hoach_id'=>1,'ke_hoach_hang_id'=>40,'group_id'=>50]);
        $fresh=$this->getJson('/api/b3/cut-session?'.$query)->assertOk()->json('cut_session');
        $payload['source_version']=$fresh['source_version'];
        $this->postJson('/api/b3/execute/cut',$payload)->assertOk();
        $this->getJson('/api/b3/cut-session?'.http_build_query($payload))->assertOk()->assertJsonPath('cut_session.operation_status','SAVED');
        $this->assertSame(1,DB::table('LichSuCat')->count());
    }
}
