<?php
namespace Tests\Feature\B3;
use Illuminate\Support\Facades\DB;
use Tests\Support\CreatesReconciliationFlow;
use Tests\TestCase;
class ReconciledStockTest extends TestCase
{
    use CreatesReconciliationFlow;
    protected function setUp():void
    {
        parent::setUp();$this->seedReconciliationFlow();
        DB::table('KeHoachCatChiTiet')->where('id',60)->update(['ChieuDaiCanCat'=>200]);
        DB::table('KeHoachCatChiTiet')->where('id',61)->update(['ChieuDaiCanCat'=>140]);
    }
    public function test_shortage_is_visible_at_scan_and_all_details_are_blocked():void
    {
        $r=$this->postJson('/api/b3/scan/resolve',['raw_qr'=>'LE-001','ke_hoach_id'=>1])->assertOk()->assertJsonPath('reservation_shortage',10);
        foreach($r->json('selected_context.groups.0.details') as $d)$this->assertFalse($d['selectable']);
    }
    public function test_session_and_write_recheck_shortage_and_resume_after_rescheduling():void
    {
        $query=http_build_query(['raw_qr'=>'LE-001','ke_hoach_id'=>1,'ke_hoach_hang_id'=>40,'group_id'=>50]);
        $this->getJson('/api/b3/cut-session?'.$query)->assertOk()->assertJsonPath('cut_session.active',false)->assertJsonPath('cut_session.reservation_shortage',10);
        $this->postJson('/api/b3/execute/cut',$this->partialPayload())->assertStatus(409)->assertJsonPath('error_code','RESERVATION_SHORTAGE');
        $this->assertSame(0,DB::table('LichSuCat')->count());
        DB::table('KeHoachCatChiTiet')->where('id',61)->update(['ChieuDaiCanCat'=>100]);
        $this->getJson('/api/b3/cut-session?'.$query)->assertOk()->assertJsonPath('cut_session.active',true)->assertJsonPath('cut_session.reservation_shortage',0);
        $this->postJson('/api/b3/execute/cut',$this->partialPayload())->assertOk();
        $this->assertDatabaseHas('TonCuonLe',['id'=>70,'SoCuoi'=>130]);
    }
}
