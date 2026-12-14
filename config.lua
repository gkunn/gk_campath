Config = {}

-- エディタを開くコマンド（ACE 必須）
Config.Command = 'campath'

-- エディタ / CRUD 用 ACE
Config.AdminAce = 'gk_campath.admin'

-- true にすると再生にも AdminAce が必要（通常は false）
Config.RequirePermissionToPlay = false

-- 開始/復帰フェードの時間 (ms) ※パスには保存されない
Config.FadeMs = 500

-- 新規パス作成・ポイント追加時の初期値（保存後はパス側の値が優先）
Config.Defaults = {
    returnDuration = 1000,       -- 視点復帰時間 (ms)
    startMode = 'default',       -- 'default' | 'at_first_fade'
    returnMode = 'direct',       -- 'direct' | 'via_first'
    returnFade = false,          -- 復帰時フェード
    returnLoopTransition = 3000, -- via_first: 最終→最初の移動 (ms)
    returnLoopHold = 0,          -- via_first: 最初での停止 (ms)
    fov = 50.0,                  -- 新規ポイントの FOV
    transition = 3000,           -- 新規ポイントの移動時間 (ms)
    hold = 0,                    -- 新規ポイントの停止時間 (ms)
}

-- フリーカム配置
Config.Freecam = {
    speed = 0.5,
    minSpeed = 0.05,
    maxSpeed = 5.0,
    speedStep = 0.05,
    lookSensitivity = 5.0,
}

-- 編集中のワールドマーカー
Config.Marker = {
    type = 28, -- sphere
    scale = 0.75,
    color = { r = 255, g = 140, b = 0, a = 120 },
    numberScale = 0.65,
    numberColor = { r = 255, g = 175, b = 40, a = 245 },
    lineColor = { r = 255, g = 140, b = 0, a = 210 },
    drawDistance = 120.0,
}

-- 再生デフォルト（Play の opts で上書き可）
Config.Playback = {
    freezePlayer = true,
    skipKey = 322, -- ESC
    allowSkip = true,
}

-- 通知文言
Config.Locale = {
    noPermission = 'このツールを使う権限がありません。',
    pathNotFound = 'カメラパスが見つかりません。',
    saved = 'カメラパスを保存しました。',
    deleted = 'カメラパスを削除しました。',
}
