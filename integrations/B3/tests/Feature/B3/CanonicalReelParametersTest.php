<?php
namespace Tests\Feature\B3;
use Illuminate\Support\Facades\DB;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Support\CreatesReconciliationFlow;
use Tests\TestCase;
class CanonicalReelParametersTest extends TestCase
{
    use CreatesReconciliationFlow;
    protected function setUp():void { parent::setUp();$this->seedReconciliationFlow(); }
    public function test_full_reel_starts_at_zero_to_length_without_client_parameters():void
    {
        $this->postJson('/api/b3/execute/cut',$this->partialPayload(['raw_qr'=>'cuontp;MB001;500;FULL','group_id'=>51,'detail_id'=>62]))->assertOk();
        $this->assertDatabaseHas('LichSuCat',['KeHoachCatChiTiet_ID'=>62,'SoDauTruoc'=>0,'SoCuoiTruoc'=>500,'SoCuoiSau'=>400,'HeSoChieu'=>1]);
    }
    public function test_partial_uses_latest_effective_stock_without_client_parameters():void
    {
        $this->postJson('/api/b3/execute/cut',$this->partialPayload())->assertOk();
        $this->assertDatabaseHas('LichSuCat',['KeHoachCatChiTiet_ID'=>60,'SoCuoiTruoc'=>330,'ChieuDaiCat'=>100,'SoCuoiSau'=>230]);
    }
    public static function forgedParameters():array
    {
        return ['renumber'=>[['end_value'=>500,'direction'=>1]],'reverse'=>[['end_value'=>330,'direction'=>-1]],
            'half pair'=>[['end_value'=>330]]];
    }
    #[DataProvider('forgedParameters')]
    public function test_client_cannot_override_canonical_reel_parameters(array $extra):void
    {
        $this->postJson('/api/b3/execute/cut',$this->partialPayload($extra))->assertStatus(422)->assertJsonPath('error_code','REEL_PARAMETERS_READ_ONLY');
        $this->assertSame(0,DB::table('LichSuCat')->count());
        $this->assertDatabaseHas('TonCuonLe',['id'=>70,'SoDau'=>0,'SoCuoi'=>330]);
    }
    public function test_legacy_parameters_equal_to_server_state_are_accepted():void
    {
        $this->postJson('/api/b3/execute/cut',$this->partialPayload(['end_value'=>330,'direction'=>1]))->assertOk();
        $this->assertDatabaseHas('TonCuonLe',['id'=>70,'SoDau'=>0,'SoCuoi'=>230]);
    }
}
