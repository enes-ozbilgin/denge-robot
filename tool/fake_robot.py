"""Sahte robot: Windows bilgisayarı CDTP89 robotu gibi BLE'den telemetri yayınlatır.

Robot hazır olmadan uygulamanın gerçek BLE yolunu (tarama, bağlanma, MTU,
satır birleştirme, yeniden bağlanma) denemek için. Sözleşme: GRno §3.1.3, SPEC.md.

    pip install winrt-Windows.Devices.Bluetooth.GenericAttributeProfile winrt-Windows.Foundation
    python tool/fake_robot.py                # 5 Hz, tam satır + \\n (sözleşme)
    python tool/fake_robot.py --chunk 20     # MTU 23'teki gibi 20 baytlık parçalar
    python tool/fake_robot.py --no-newline   # satır sonu yok, yalnız {...}
    python tool/fake_robot.py --hz 1         # şartnamenin alt sınırı
    python tool/fake_robot.py --cycle        # 20 s'de bir: tam satır → 20 bayt
                                             # → satır sonu yok → sessiz (takılma)

Windows yayında bilgisayarın adını kullanır (CDTP89 değil): uygulamada
"Yakındaki cihazlar" listesinde "UART: robot olabilir" satırına dokunun.
Windows her yeni yayında adresini değiştirir; bu yüzden betiği kapatıp açmak
gerçek robotun (sabit MAC) kapanıp açılmasından farklıdır: uygulamada yeniden
seçmek gerekir. Aynı bağlantıda kopma/yeniden bağlanmayı denemek için --cycle.
"""

import argparse
import asyncio
import json
import math
import time
import uuid

from winrt.windows.devices.bluetooth.genericattributeprofile import (
    GattCharacteristicProperties,
    GattLocalCharacteristicParameters,
    GattProtectionLevel,
    GattServiceProvider,
    GattServiceProviderAdvertisingParameters,
)

SERVICE = uuid.UUID("6e400001-b5a3-f393-e0a9-e50e24dcca9e")  # Nordic UART
TX = uuid.UUID("6e400003-b5a3-f393-e0a9-e50e24dcca9e")  # robot -> telefon (bildirim)


def telemetry(seq: int, t: float) -> dict:
    charging = int(t // 20) % 2 == 1  # 20 s'de bir şarja girip çıkar
    return {
        "t": int(t * 1000),
        "seq": seq,
        "pitch": round(4 * math.sin(t * 1.2), 2),
        "yaw": round(t * 10 % 360, 1),
        "bat_v": 11.62,
        "bat_pct": 78,
        "chg": int(charging),
        "docked": int(charging),
        "mode": "DOCK" if charging else "DENGE",
        "cmd": "DUR",
    }


async def main(args: argparse.Namespace) -> None:
    created = await GattServiceProvider.create_async(SERVICE)
    provider = created.service_provider
    if provider is None:
        raise SystemExit(f"GATT sunucusu açılamadı (Bluetooth açık mı?): {created.error}")

    params = GattLocalCharacteristicParameters()
    params.characteristic_properties = GattCharacteristicProperties.NOTIFY
    params.read_protection_level = GattProtectionLevel.PLAIN
    params.write_protection_level = GattProtectionLevel.PLAIN
    tx = (await provider.service.create_characteristic_async(TX, params)).characteristic

    def on_subscribers(ch, _):
        clients = ch.subscribed_clients
        if clients:
            size = clients[0].max_notification_size
            print(f"telefon bağlandı, bildirim en çok {size} bayt (MTU {size + 3})", flush=True)
        else:
            print("telefon ayrıldı", flush=True)

    tx.add_subscribed_clients_changed(on_subscribers)

    adv = GattServiceProviderAdvertisingParameters()
    adv.is_connectable = True
    adv.is_discoverable = True
    provider.start_advertising(adv)
    print(
        f"Yayında: {args.hz} Hz, parça={args.chunk or 'tam satır'}, "
        f"satır sonu={'yok' if args.no_newline else 'var'}. Ctrl+C ile kapat.",
        flush=True,
    )

    # --cycle: (ad, parça, satır sonu yok, sessiz) 20 s'de bir sıradaki.
    phases = [
        ("tam satır", 0, False, False),
        ("20 baytlık parçalar (MTU 23)", 20, False, False),
        ("satır sonu yok", 0, True, False),
        ("sessiz: bağlı ama veri yok (takılma)", 0, False, True),
    ]
    t0, seq, phase = time.monotonic(), 0, None
    try:
        while True:
            seq += 1  # bağlı olmasa da sayar: kopmada kaçan paketler "kayıp" görünür
            chunk, no_newline, silent = args.chunk, args.no_newline, False
            if args.cycle:
                p = phases[int((time.monotonic() - t0) // 20) % len(phases)]
                if p != phase:
                    phase = p
                    print(f"[{time.strftime('%H:%M:%S')}] mod: {p[0]}", flush=True)
                _, chunk, no_newline, silent = p
            clients = tx.subscribed_clients
            if clients and not silent:
                line = json.dumps(telemetry(seq, time.monotonic() - t0), separators=(",", ":"))
                data = line.encode() + (b"" if no_newline else b"\n")
                step = chunk or len(data)
                if step > clients[0].max_notification_size:
                    print(f"UYARI: {step} bayt > bildirim sınırı; telefon kesik alır", flush=True)
                for i in range(0, len(data), step):
                    await tx.notify_value_async(data[i : i + step])
            await asyncio.sleep(1 / args.hz)
    finally:
        provider.stop_advertising()


if __name__ == "__main__":
    p = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    p.add_argument("--hz", type=float, default=5.0, help="paket hızı (GRno hedefi 5)")
    p.add_argument("--chunk", type=int, default=0, help="satırı N baytlık bildirimlere böl")
    p.add_argument("--no-newline", action="store_true", help="satır sonu gönderme")
    p.add_argument("--cycle", action="store_true", help="20 s'de bir mod değiştir (yukarıya bakın)")
    try:
        asyncio.run(main(p.parse_args()))
    except KeyboardInterrupt:
        print("kapatıldı")
