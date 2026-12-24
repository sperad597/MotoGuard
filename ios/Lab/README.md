# MotoGuard 16 · iPhone 停車測試

原生實驗版，尚未編譯、簽署或實機驗證。只顯示預覽、目標數及處理時間。沒有錄影、測距、碰撞預警或行駛用途。

## 建立

在裝有 Xcode、XcodeGen、CocoaPods 的 Mac 上使用本資料夾的新副本。在 ios/Lab 執行 `bash prepare.sh`。腳本會下載及核對 YOLOv10n 和 YOLOv10s，重建 project.yml、Podfile 和 Xcode 專案，然後開啟 workspace。請勿將模型、Pods 或簽署資料提交到 Git。下載來源為 Hugging Face onnx-community，發行前請審核各模型和依賴套件授權。

在 Xcode 選擇 MotoLab target，修改 Bundle Identifier 至唯一名稱，在 Signing & Capabilities 選擇自己的 Team。連接 iPhone，使用 Release 設定執行。僅支援直向後置鏡頭。

## 比較

停車後固定手機，使用同一段未畫框道路影片在另一屏幕重播。每次測試前停止上一輪，從相同位置開始。較公平的比較需要重複測試並調換順序。選 10n CPU、10n ML、10s CPU、10s ML。每輪略過啟動階段，記錄最近 30 格平均與最慢處理時間。不得將 ML 選項當成已驗證使用 Neural Engine。

每次只處理一格，捨棄積壓畫面。數字包括影像預處理及推論，不包括鏡頭曝光到顯示延遲。門檻 30%，車輛包括汽車、貨車、巴士及電單車。0 個不代表安全。本版不包含網頁的雙模型補查。