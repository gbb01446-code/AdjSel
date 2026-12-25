# AdjSel 0.2.2

Rotorflightの調整対象をレバースイッチで選ぶEdgeTX Widget。
Edit／SelectスイッチはTX-set_RF2と共用する（TX-set側はT2/T3で
回転数・コレクティブを編集、AdjSelはT1/T4で調整するので競合しない）。
設計は2026-12-22/23に確定し、2026-12-24にSW1〜6方式から
レバー方式へ変更。FC側の設定はWidgetの後に行う。

## 操作

| Edit | AdjSel（T1/T4） |
|---|---|
| 奥 | 調整不可（Selectはどれでも） |
| 中 | Selectで選んだP/F/Dが調整可能 |
| 手前 | MasterGainが調整可能（Selectはどれでも） |

Selectは奥=P／中=F／手前=D。T1がCyclic/Roll側、T4がYaw/Pitch側。

- Edit／Selectを動かしてからSettleDelay（既定250ms）位置が安定し、
  かつ両トリムが中央のときに選択が確定する。奥→手前へ動かすとき
  中段を通過しても、P/F/Dが一瞬有効になったり読み上げられたりしない。
- 確定した選択をGV3へ書く（MasterGain -60 / P -20 / F +20 / D +60、
  無効・未確定は-100）。
- FM0/1/2はRotorflightのProfiles/Rates 1/2/3に対応する。FMが
  変わったら表示のラッチを消し、トリム中央で選択を再確定して
  項目名を再アナウンスする。トリムが倒れている間はGV3を-100に
  して調整を無効にする。

## 役割分担

- Widget / EdgeTX側：CH9出力まで。
  - CH9 Mixer：Source GV3、Weight 100の1行だけ。無効状態は
    GV3=-100自体が持つので、ゲート用Logical Switchも2行目も不要。
    フェイルセーフは-100。
- FC側：CH9のEnable Rangeで項目群を切り分け、トリムチャンネルで
  軸を切り分ける。

## 送信機側の前提設定

- Edit／SelectはWidgetオプション（EditSwitch／SelectSwitch、SOURCE型）
  でスイッチを選ぶ。TX-set_RF2のEditSwitchと同じ方式で、
  送信機内チャンネルは不要。
- AdjF / AdjVテレメトリが読めること。
- GV3：Name ADJ、-100〜+100、FM0初期値-100、FM1〜FM8はFM0を継承。
  GV1/GV2はTX-set_RF2の回転数・コレクティブ用。

## 表示 / 音声

- 1行表示（最終的にTX-set_RF2の3行目へ統合するイメージ）。
  AdjFを項目名に変換してAdjVと並べる。AdjF/AdjVは約3秒で0に戻る
  ため、最後の非ゼロ値を保持して表示する。
- 項目名は調整可能に切り替わったときに読み上げる。音声は
  `WIDGETS/AdjSel/sounds/` の `mastergain.wav` / `p.wav` /
  `f.wav` / `d.wav`。ファイルがなければ無音。
- 値は、AdjVが1以上変化したとき、またはAdjFが変わったときに
  読み上げる（AdjVが0のときは読まない）。トリム長押しで連続変化
  する間は読まず、AnnounceDelay経過後の最新値だけを読む。

## オプション

VoiceItem、VoiceValue、AnnounceDelay（150ms）、EditSwitch、
SelectSwitch、SettleDelay（250ms）、GvNo（3）、TxtColor、ActColor。

## 状態

デスクトップモックで27/27パス（`tests/run_tests.py`、lupaが必要）。
これはロジックの確認のみで、実機未確認項目は次のとおり。
Edit／Selectスイッチの読み取り、AdjF/AdjVセンサーの読み取り、wav再生、
GV3→CH9出力。

モデル画面に置くのは1インスタンスだけにすること。

## セットアップ手順

前提：EdgeTXカラー送信機、Rotorflight（AdjF/AdjVテレメトリが読める
ファームウェア）、3ポジションのレバースイッチ2つ（Edit／Select）、
3POSトグルに設定したトリム2つ（T1／T4）。

### 送信機側

1. `WIDGETS/AdjSel/` をSDカードの `WIDGETS/` へコピーし、モデル画面に
   AdjSelを1つだけ配置する。オプションでEditSwitch／SelectSwitchに
   使うレバースイッチを選ぶ。
2. GV3を作成する：Name ADJ、Min/Max -100/+100、FM0初期値-100、
   FM1〜FM8はFM0を継承。
3. MixesでCH9に1行入れる：Source GV3、Weight 100。OutputsでCH9の
   フェイルセーフを-100にする。
4. トリムT1をCH10、T4をCH12へ割り当て、Flight ModeのTrim設定で
   3POSトグル（3P）にする。フェイルセーフは中央（0）。

### FC側（Rotorflight Configurator、Adjustmentsタブ）

Enable ChannelはCH9に対応するAUX、Value ChannelはT1=CH10／
T4=CH12に対応するAUX。Decrease Range 900〜1250µs、
Increase Range 1750〜2100µsが目安。

| 項目 | Enable Range | Value Ch | Step目安 |
|---|---|---|---:|
| Cyclic MasterGain | 1100〜1349µs | T1 | 5 |
| Yaw MasterGain | 1100〜1349µs | T4 | 2 |
| Roll P | 1350〜1499µs | T1 | 2 |
| Pitch P | 1350〜1499µs | T4 | 2 |
| Roll F | 1500〜1649µs | T1 | 5 |
| Pitch F | 1500〜1649µs | T4 | 5 |
| Roll D | 1650〜1900µs | T1 | 5 |
| Pitch D | 1650〜1900µs | T4 | 5 |

注意：

- 既存の常時有効なAdjustmentスロット（MasterGain等）は、Edit奥でも
  効いてしまうので無効化するか上記へ置き換えること。
- Enable Rangeの境界はCH9の5状態（約1000/1200/1400/1600/1800µs）の
  中間。Receiverタブで実測し、ずれが大きければ実測の中間に寄せる。
- Value Rangeは飛行中に許容できる範囲に絞ること。
- 調整値は即時反映され、disarm時に保存される。

## ライセンス

MIT License（LICENSE参照）。
