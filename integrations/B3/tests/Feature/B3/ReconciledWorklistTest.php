<?php
namespace Tests\Feature\B3;
use Illuminate\Support\Facades\DB;
use Tests\Support\CreatesReconciliationFlow;
use Tests\TestCase;
class ReconciledWorklistTest extends TestCase
{
    use CreatesReconciliationFlow;
    public function test_worklist_preserves_plan_and_displays_effective_actual_length_and_markers():void
    {
        $this->seedReconciliationFlow();
        $this->postJson('/api/b3/execute/cut',$this->partialPayload())->assertOk();
        // Simulate the effective fields published atomically by B2; original B3 ledger stays unchanged.
        DB::table('LichSuCat')->where('KeHoachCatChiTiet_ID',60)->update(['ChieuDaiCat'=>80,'SoCuoiCat'=>250,'SoCuoiSau'=>250]);
        DB::table('TonCuonLe')->where('id',70)->update(['SoCuoi'=>250]);
        foreach(['/api/b3/plans/1/worklist','/api/b3/worklist'] as $url){
            $rows=$this->getJson($url)->assertOk()->json('rows');
            $r=collect($rows)->firstWhere('detail_id',60);
            $this->assertTrue($r['completed']);$this->assertSame(100,$r['planned_length']);
            $this->assertSame(80,$r['actual_length']);$this->assertSame(80,$r['chieu_dai_lay']);
            $this->assertSame([330,250],[$r['so_dau'],$r['so_cuoi']]);
            $done=$this->getJson($url.'?section=completed&page=1')->assertOk()->json('rows.0');
            $this->assertSame(100,$done['planned_length']);$this->assertSame(80,$done['actual_length']);
            $this->assertSame(80,$done['chieu_dai_lay']);$this->assertSame([330,250],$done['so_da_cat']);
        }
        $pending=$this->getJson('/api/b3/plans/1/worklist?section=pending')->assertOk()->json('rows');
        foreach($pending as $r){$this->assertNull($r['actual_length']);$this->assertSame($r['planned_length'],$r['chieu_dai_lay']);}
    }
}
