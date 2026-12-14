# gk_campath

場所紹介用のシネマティック・カメラパスを作成・再生する FiveM リソースです。

- **パスの作成・編集** … 管理コマンド `/campath`（ACE 権限が必要）
- **再生** … 他スクリプトから `exports` / イベントで呼び出す
<img width="605" height="406" alt="image" src="https://github.com/user-attachments/assets/219e6860-9cb6-4b4d-9b5c-38a9977fd57b" />
<img width="1130" height="1187" alt="image" src="https://github.com/user-attachments/assets/bc274168-a81c-402d-8187-90ee5a951cc9" />
<img width="2559" height="1439" alt="image" src="https://github.com/user-attachments/assets/33938242-c7ac-477b-8488-1bfc053c85a6" />
<img width="2559" height="1439" alt="image" src="https://github.com/user-attachments/assets/fe4c9935-ffb1-4dc4-9c11-4cdc4ba7429d" />

## 依存

- [oxmysql](https://github.com/overextended/oxmysql)
- [ox_lib](https://github.com/overextended/ox_lib)

## インストール

1. `gk_campath` を `resources` に配置する
2. `server.cfg` に追加する:

```cfg
ensure oxmysql
ensure ox_lib
ensure gk_campath

# エディタ権限（管理者グループなど）
add_ace group.admin gk_campath.admin allow
```

3. `sql/schema.sql` をデータベースで実行する

## パスの設定（管理ツール）

権限のあるプレイヤーがゲーム内で設定可能です。

1. 権限のあるプレイヤーでサーバーに入り、チャットで `/campath` を実行する
2. **新規作成** を押す
3. **パス名 (ID)** に任意の識別名を入力する（他スクリプトから再生するときのキー）
   - 例：`showroom_main`
4. **表示名** を任意で入力する
   - 例：`ショールーム本館`
5. **+ 追加** を押し、フリーカムで視点を決めて `Enter` で保存する（`Esc` でキャンセル）
6. 必要な分だけポイントを追加する
7. **全体時間**（移動+停止の合計・自動表示）を確認する
8. 必要なら **詳細設定** で開始演出・視点復帰を設定する
9. 必要なら **カスタム** で移動時間の合計を均等配分する（停止時間は含まれず、決定後に既存の停止時間が加算される）
10. 各点の移動時間・停止時間を調整し、**プレビュー** で確認後 **保存** する

保存した **パス名 (ID)** と同じ文字列を、他スクリプト側の再生呼び出しに指定します。

## 他スクリプトからの再生

管理ツールで保存したパスを、**パス名 (ID) と同じ文字列**で呼び出します。  
以下のコード内のパス名は例(showroom_main)です。実際に保存した ID に置き換えてください。

### Client から再生する

**最小構成**

```lua
exports.gk_campath:Play('showroom_main')
```

**オプション付き + 完了後の処理**

```lua
exports.gk_campath:Play('showroom_main', {
    freezePlayer = true, -- 再生中プレイヤーを固定
    allowSkip = true,    -- Esc でスキップ可（画面に案内表示）
}, function(result)
    if result.skipped then
        print('スキップされました', result.reason)
        return
    end

    -- 再生完了後に続けたい処理
    print('再生が完了しました')
end)
```

途中停止・再生中判定:

```lua
exports.gk_campath:Stop()
local playing = exports.gk_campath:IsPlaying()
```

### Server から特定プレイヤーへ再生する

```lua
-- source = 再生させたいプレイヤー
exports.gk_campath:PlayFor(source, 'showroom_main', {
    freezePlayer = true,
    allowSkip = true,
})
```

### イベントで再生・完了を扱う（Client）

```lua
TriggerEvent('gk_campath:client:play', 'showroom_main', {
    freezePlayer = true,
})

TriggerEvent('gk_campath:client:stop')

AddEventHandler('gk_campath:client:finished', function(result)
    if result.pathName ~= 'showroom_main' then
        return
    end

    if result.skipped then
        return
    end

    -- 再生完了後の処理
end)
```

### オプション一覧

| キー | 型 | デフォルト | 説明 |
|------|----|------------|------|
| `freezePlayer` | boolean | `true` | 再生中プレイヤー操作を止める |
| `allowSkip` | boolean | `true` | Esc でスキップを許可する（画面下に案内を表示） |

### HUD について

`gk_campath` 自体は HUD の非表示・再表示を行いません。  
使用中の HUD リソースに合わせて、呼び出し側で制御してください。

例（client）:

**JG HUD**

```lua
exports['jg-hud']:hideHud()

exports.gk_campath:Play('showroom_main', {
    freezePlayer = true,
    allowSkip = true,
}, function(result)
    exports['jg-hud']:showHud()
end)
```

**qbx_hud（Qbox）**

`qbx_hud` の標準イベント（`qbx_hud:client:hideHud`）は車両 HUD のみ対象のため、
プレイヤー HUD も含めて隠す場合は例として `qbx_hud/client/main.lua` の末尾に
以下の export を追加して呼び出します。
※シネマティックモードを使用

```lua
-- qbx_hud/client/main.lua に追加
exports('SetCinematicMode', function(state)
    local enabled = state == true
    sharedConfig.menu.isCineamticModeChecked = enabled
    CreateThread(function()
        cinematicShow(enabled)
    end)
end)
```

```lua
-- 呼び出し側（client）
exports.qbx_hud:SetCinematicMode(true)

exports.gk_campath:Play('showroom_main', {
    freezePlayer = true,
    allowSkip = true,
}, function(result)
    exports.qbx_hud:SetCinematicMode(false)
end)
```

> 利用中の HUD のドキュメントに合わせて、非表示 / 再表示の呼び出しを書き換えてください。
