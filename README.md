# AdjSel 0.2.2

Rotorflight adjustment-target selector widget for EdgeTX, lever-switch
version. The Edit/Select levers are shared with TX-set_RF2 (which edits
headspeed/collective on T2/T3; AdjSel adjusts on T1/T4, so they do not
conflict). Design fixed 2026-12-22/23, changed from SW1-SW6 to levers
2026-12-24; FC-side settings come after the widget.

## Operation

| Edit | AdjSel (T1/T4) |
|---|---|
| back | adjustment disabled (any Select) |
| middle | P/F/D adjustable, chosen by Select |
| front | MasterGain adjustable (any Select) |

Select back/middle/front = P/F/D. T1 is Cyclic/Roll, T4 is Yaw/Pitch.

- A selection confirms only after Edit/Select has been stable for
  SettleDelay (default 250 ms) with both trims centred, so passing
  through Edit middle on the way to MasterGain enables and announces
  nothing en route.
- The confirmed selection is written to GV3
  (MasterGain -60 / P -20 / F +20 / D +60; -100 = disabled/unconfirmed).
- FM0/1/2 map to Rotorflight Profiles/Rates 1/2/3. An FM change clears
  the display latch and re-confirms with item announcement once the
  trims are centred; while a trim is deflected GV3 stays -100.

## Division of responsibility

- Widget / EdgeTX side: up to CH9 output.
  - CH9 mixer: one line, Source GV3, Weight 100. GV3 itself carries
    the disabled state (-100), so no gating switch or second line is
    needed. Failsafe -100.
- FC side: splits the item group by Adjustment Enable Range and the axis
  by trim channel.

## Transmitter setup assumed

- Edit/Select chosen in the widget options (EditSwitch/SelectSwitch,
  SOURCE type), same style as TX-set_RF2's EditSwitch; no
  transmitter-internal channels needed.
- AdjF / AdjV telemetry readable.
- GV3: name ADJ, -100..+100, FM0 initial -100, other FMs inherit FM0.
  GV1/GV2 belong to TX-set_RF2 headspeed/collective.

## Display / voice

- One line (to become TX-set_RF2's third row): AdjF as item name +
  AdjV, latched across the ~3 s AdjF/AdjV zero return.
- Item name voiced when adjustment becomes enabled, from
  `WIDGETS/AdjSel/sounds/` (`mastergain.wav`, `p.wav`, `f.wav`,
  `d.wav`); silent if the file is absent.
- Value voiced when AdjV changes by >= 1 or AdjF changes (AdjV ~= 0),
  latest value only, after AnnounceDelay.

## Options

VoiceItem, VoiceValue, AnnounceDelay (150 ms), EditSwitch,
SelectSwitch, SettleDelay (250 ms), GvNo (3), TxtColor, ActColor.

## Status

Desktop mock harness: 27/27 (`tests/run_tests.py`, needs lupa).
Logic proof only. Not yet verified on hardware: lever switch reading,
AdjF/AdjV sensor reading, wav playback, GV3 -> CH9 output.
Place exactly one instance on a model screen.

## Setup

Requirements: EdgeTX colour radio, Rotorflight firmware with readable
AdjF/AdjV telemetry, two 3-position lever switches (Edit/Select), and
two trims set to 3POS toggle (T1/T4).

### Transmitter

1. Copy `WIDGETS/AdjSel/` to `WIDGETS/` on the SD card and place exactly
   one AdjSel instance on a model screen. Choose the Edit/Select lever
   switches in the widget options (EditSwitch/SelectSwitch).
2. Create GV3: name ADJ, min/max -100/+100, FM0 initial -100, FM1-FM8
   inherit FM0.
3. Mixes: one line on CH9, Source GV3, Weight 100. Outputs: CH9
   failsafe -100.
4. Assign trim T1 to CH10 and T4 to CH12, set both trims to 3POS toggle
   (3P) in the Flight Mode trim settings. Failsafe centre (0).

### Flight controller (Rotorflight Configurator, Adjustments tab)

Enable Channel is the AUX corresponding to CH9; Value Channels are the
AUX for T1=CH10 / T4=CH12. Decrease range 900-1250 us, increase range
1750-2100 us as a starting point.

| Function | Enable Range | Value Ch | Step guide |
|---|---|---|---:|
| Cyclic MasterGain | 1100-1349 us | T1 | 5 |
| Yaw MasterGain | 1100-1349 us | T4 | 2 |
| Roll P | 1350-1499 us | T1 | 2 |
| Pitch P | 1350-1499 us | T4 | 2 |
| Roll F | 1500-1649 us | T1 | 5 |
| Pitch F | 1500-1649 us | T4 | 5 |
| Roll D | 1650-1900 us | T1 | 5 |
| Pitch D | 1650-1900 us | T4 | 5 |

Notes:

- Disable or replace any older always-enabled Adjustment slots
  (e.g. MasterGain), otherwise they bypass the Edit-back lock.
- Enable Range boundaries sit midway between the five CH9 states
  (about 1000/1200/1400/1600/1800 us). Measure CH9 in the Receiver
  tab and move boundaries to the measured midpoints if needed.
- Restrict each Value Range to what is acceptable in flight.
- Adjusted values apply immediately and are saved on disarm.

## License

MIT License (see LICENSE).
