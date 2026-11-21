<?php
namespace App\Services\B3;

use App\Repositories\B3\InventoryRepository;
use App\Support\B3\B3Exception;

class ReelParameters
{
    public function __construct(private InventoryRepository $inventory) {}

    public function forSource(array $source): array
    {
        $start = $source['source_type'] === 'CUON_LE' ? (int)$source['partial']['SoDau'] : 0;
        $end = $source['source_type'] === 'CUON_LE' ? (int)$source['partial']['SoCuoi'] : (int)$source['chieu_dai_1cuon'];
        return ['start'=>$start, 'end'=>$end, 'direction'=>$start <= $end ? 1 : -1, 'length'=>abs($end-$start)];
    }

    public function assertUnchanged(?int $end, ?int $direction, array $parameters): void
    {
        if ($end === null && $direction === null) return;
        if ($end !== $parameters['end'] || $direction !== $parameters['direction']) {
            throw B3Exception::make('REEL_PARAMETERS_READ_ONLY', 'Thông số cuộn chỉ được sửa tại màn hình Chi tiết thực hiện kế hoạch ở B2. Vui lòng tải lại thông số trước khi cắt.', 422);
        }
    }

    public function reservationShortage(array $source): int
    {
        return $source['source_type'] === 'CUON_LE'
            ? max(0, $this->inventory->partialReservedLength((int)$source['ton_cuon_le_id']) - $this->forSource($source)['length']) : 0;
    }

    public function shortageMessage(int $shortage): string
    {
        return "Cuộn thiếu {$shortage} m so với số mét đã đặt trước. Vui lòng điều chỉnh kế hoạch trước khi cắt tiếp.";
    }
}
