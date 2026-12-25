// 更新紀錄的內容（自動產生，請不要直接修改）。
// 要改內容：改 v4dev/update_notes_src.py，再執行 python3 gen_notes.py。

class UpdateNote {
  const UpdateNote(this.version, this.date, this.users, this.dev);
  final String version;
  final String date;
  final Map<String, List<String>> users;
  final List<String> dev;
}

const List<UpdateNote> kUpdateNotes = <UpdateNote>[
  UpdateNote('2.8.0', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Fixed songs that freeze on “loading” and never start. A frozen song is now restarted automatically after 2 seconds (it used to take 12). If one song keeps freezing, it is skipped with a message.',
      'Two songs in a row with different file types (for example m4a, then mp3) now switch over smoothly at the end of the song.',
      'The Notifications page has a new look: round colored icons, section titles with icons and counts, “Today / Yesterday” groups, and a soft glow on things that arrived since you last opened it.',
      'Radio: Thai added to the language buttons.',
    ],
    'zh_TW': <String>[
      '修好歌卡在「載入中」不會播的問題：卡住 2 秒就會自動重新載入（以前要等 12 秒）。如果同一首一直卡住，會自動跳到下一首並提示。',
      '前後兩首歌的檔案格式不一樣時（例如 m4a 接 mp3），歌快結束時改由 App 自己順順地換歌。',
      '通知頁換新外觀：圓角彩色圖示、區塊標題有圖示和數量、依「今天／昨天」分組，上次打開之後才新來的會有淡淡的顏色。',
      '電台：語言按鈕加了泰語。',
    ],
    'zh_CN': <String>[
      '修好歌卡在“载入中”不会播的问题：卡住 2 秒就会自动重新载入（以前要等 12 秒）。如果同一首一直卡住，会自动跳到下一首并提示。',
      '前后两首歌的文件格式不一样时（例如 m4a 接 mp3），歌快结束时改由 App 自己顺顺地换歌。',
      '通知页换新外观：圆角彩色图标、区块标题有图标和数量、按“今天／昨天”分组，上次打开之后才新来的会有淡淡的颜色。',
      '电台：语言按钮加了泰语。',
    ],
  }, <String>[
    '【原因（從 2.7.11 的播放記錄看）】兩次卡住（08:36:55、08:42:59）都是「自動無縫接歌」接到同一首 mp3（歌 37「紅色高跟鞋」，清單第 103／114 首），狀態停在 buffering pos≈0 直到 12 秒的看門狗重新載入；重新載入後 0.6 秒內就 ready。自己按下一首／上一首／拖進度條進同一首歌，每次都 0.2～0.65 秒就好。所以問題出在「播放器自己無縫換歌」那一刻，不是檔案壞掉（fileExists=true、沒有 PLAYER ERROR）。',
    '【推測】前一首大概是 m4a/aac，接 mp3 時解碼器要重建，ExoPlayer 的無縫轉場偶爾會卡住（跟手機機型有關）。這是推測，還沒證實；這版同時加了詳細記錄，下次再卡就能確認。',
    '【修法 1】新增 stall_guard.dart（純函式，不碰播放器）：kStallFastMs=2000。controller.dart 的 _hookPlayLog 在 playing 且狀態是 buffering/loading 時啟動 _stallTimer，2 秒還在轉就 recoverPlayback(fast:true)，把這一首在原位置重新載入。載入中（_loadsInFlight>0）或正在補救（_recovering）時不算卡住；原本 12 秒的看門狗留著當備援。',
    '【修法 1 的保護】fast 補救 10 分鐘最多 4 次（一般的還是 5 分鐘 3 次）。同一首 2 分鐘內補救兩次還是卡，第三次直接 _skip(1) 跳下一首並顯示 play_stuck_skipped，避免一直重來。',
    '【修法 2】_onHandoffPos（監聽 player.positionStream）：離結尾 ≤450 毫秒×倍速、而且下一首的格式家族不同（audioFamily：mp3 / aac(m4a,mp4,3gp) / ogg(opus) / flac / wav / amr / wma / midi）時，由 App 自己 player.seek(Duration.zero, index: 下一格)，跟按「下一首」同一條路。只在這些情況做：本機歌、歌長 ≥4 秒、已播 ≥1.5 秒、不是單曲循環、不是 A-B 區段、沒有在載入、同一格只做一次。格式一樣的照舊無縫。代價：格式不同的兩首之間會有一個很短的空檔（約 0.1～0.3 秒），歌尾最後不到半秒會被切掉。',
    '【記錄】現在每次換歌都寫一行：track: 上一首 id (副檔名) -> 這一首 id (副檔名) by=auto|cmd；App 自己換的寫 handoff: …；recover 那行多了上一首的 id 和副檔名，結尾有 recover done。下次貼記錄時看：卡住前有沒有 track …by=auto、前一首是什麼副檔名、有沒有 handoff。',
    '【沒做】沒有改整個佇列引擎（現在是整份清單一次丟給播放器，114 首）。沒辦法在手機上試之前，大改風險太高；如果這版還是常卡，下一步就是改成只放目前這首附近的幾首（視窗式清單）。',
    '【通知頁】activity_page.dart：_row 圖示放在 42px 圓角淡色底；_head 有圖示＋數量＋細線；Recent 與 History 依日期插「今天／昨天／月/日」標題（_withDays；Recent 全部都是今天就不插；dayDiff 用 UTC 算，跨夏令時間不會差一天），列上只顯示幾點（fmtClock）；打開頁面時先記下 seenAt／historySeenAt，比它新的列用淡色底＋彩色邊框（isNew）；沒有任何東西時顯示大圓圈圖示＋一句話。點擊、刪除、復原、紅色 NEW 框的行為都沒變。系統通知（手機上方的通知）沒有動。',
    '【電台】online_ui.dart 的 _kLangs 加了 thai（ไทย）；預設熱門清單本來就會跟著手機國碼。',
    '【測試】新增 test_stall.py（stall_guard 的 Python 移植＋controller 接線檢查）；舊的靜態測試更新。Dart 在這裡沒有編譯，全部都還沒在手機上測。',
  ]),
  UpdateNote('2.7.13', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'While a new song, merge, clip or download is being made, a small spinning ring shows on the bell. Tap the bell to see the progress.',
      'The progress bar on the Clip & Merge and Videos pages is gone.',
    ],
    'zh_TW': <String>[
      '做新歌、合併、剪輯或下載的時候，鈴鐺右下角會出現一個轉動的小圓環，點鈴鐺就能看進度。',
      'Clip & Merge 和影片頁上面的進度條拿掉了。',
    ],
    'zh_CN': <String>[
      '做新歌、合并、剪辑或下载的时候，铃铛右下角会出现一个转动的小圆环，点铃铛就能看进度。',
      'Clip & Merge 和视频页上面的进度条拿掉了。',
    ],
  }, <String>[
    'ActivityBell（activity_page.dart）：BgJobs.instance.any 時在右下角畫 14px 的琥珀色 CircularProgressIndicator；和粉紅「有新東西」小點分開，可同時出現。',
    'list_pages.dart、video_ui.dart 不再放 BgJobBanner（類別留在 bg_job.dart）。進度輪詢是 BgJobs 自己的 1 秒 Timer，不依賴橫幅，所以通知頁的進度條照常更新。',
    'test_jobs.py 改成檢查橫幅已移除；test_v279.py 加鈴鐺轉圈的檢查。還沒在手機上測。',
  ]),
  UpdateNote('2.7.12', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'New “Update notes” page in Settings: see what changed in every version.',
    ],
    'zh_TW': <String>[
      '設定裡新增「更新紀錄」頁：可以看每個版本改了什麼。',
    ],
    'zh_CN': <String>[
      '设置里新增“更新记录”页：可以看每个版本改了什么。',
    ],
  }, <String>[
    '新增 update_notes_page.dart（頁面）、update_notes_data.dart（自動產生，不要直接改）。',
    '內容來源是 v4dev/update_notes_src.py：每次發版先在 NOTES 最前面加一筆（users 給使用者、dev 給你），再跑 python3 gen_notes.py。',
    '入口在 設定 > 更新紀錄（Playback log 上面）。「給開發者看」分頁目前所有人都看得到；之後要只給你看，加一個開關即可。',
    '新增 test_notes.py：目前版本沒有更新紀錄就打包失敗，避免忘記寫。',
    '還沒在手機上測。',
  ]),
  UpdateNote('2.7.11', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Notifications “Recent” now keeps things for 1 day. Alarm, countdown, reminder and stopwatch records move on to History automatically.',
    ],
    'zh_TW': <String>[
      '通知的「最近」只留 1 天；鬧鐘、倒數、提醒、碼錶的記錄會自動留在歷史記錄裡。',
    ],
    'zh_CN': <String>[
      '通知的“最近”只留 1 天；闹钟、倒数、提醒、秒表的记录会自动留在历史记录里。',
    ],
  }, <String>[
    'activity.dart：recentDays 7 → 1。鬧鐘類（rang/watch）超過 1 天只設 hideRecent，歷史記錄留 keepDays=30 天；job/deleted 通知超過 1 天進已刪除（trash）。',
    '使用說明 bell 那一行同步改成 1 天。',
  ]),
  UpdateNote('2.7.10', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'The “Deleted” tab moved into History (trash button, top right).',
      'The four tabs now fit the screen, so the History dot is always visible.',
    ],
    'zh_TW': <String>[
      '「已刪除」搬進歷史記錄裡面（右上角垃圾桶按鈕）。',
      '上面四個分頁剛好排滿螢幕，History 的小紅點一定看得到。',
    ],
    'zh_CN': <String>[
      '“已删除”搬进历史记录里面（右上角垃圾桶按钮）。',
      '上面四个分页刚好排满屏幕，History 的小红点一定看得到。',
    ],
  }, <String>[
    'activity_page.dart：_tab==4 仍是「已刪除」畫面，但沒有分頁標籤；History 右上角垃圾桶設 _tab=4，左上角箭頭與返回鍵（WillPopScope）先回 _tab=3。',
    '分頁 chip 改成 Row + Expanded + FittedBox(scaleDown)，字 13.5。_tab>=3 都算看歷史記錄（dispose 標已讀）。',
  ]),
  UpdateNote('2.7.9', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Deleting an alarm/countdown/reminder/stopwatch record from Recent keeps it in History (and the other way round).',
      'Empty sections (alarms, reminders, stopwatch, countdown) are hidden.',
      '“Clear” now has an Undo button.',
      'The bell dot disappears after one look; playing songs no longer lights it.',
      'Tap a finished reminder to see its details; tap an upcoming reminder to see or delete it.',
      'Tap “video saved” to jump to the video list.',
      'Removed “Find lyrics automatically” from Settings.',
    ],
    'zh_TW': <String>[
      '在「最近」刪掉鬧鐘、倒數、提醒、碼錶的記錄，歷史記錄裡還在（反過來也一樣）。',
      '沒有內容的區塊（鬧鐘、提醒、碼錶、倒數）整塊隱藏。',
      '「Clear」清除後可以按「復原」。',
      '鈴鐺的小紅點看一次就消失；聽歌不會再讓它亮。',
      '提醒響了可以點開看明細；接下來的提醒可以點開查看或刪除。',
      '影片剪好或合併好的通知，點了直接跳到影片清單。',
      '設定裡拿掉「自動找歌詞」。',
    ],
    'zh_CN': <String>[
      '在“最近”删掉闹钟、倒数、提醒、秒表的记录，历史记录里还在（反过来也一样）。',
      '没有内容的区块（闹钟、提醒、秒表、倒数）整块隐藏。',
      '“Clear”清除后可以按“撤销”。',
      '铃铛的小红点看一次就消失；听歌不会再让它亮。',
      '提醒响了可以点开看明细；接下来的提醒可以点开查看或删除。',
      '视频剪好或合并好的通知，点了直接跳到视频列表。',
      '设置里拿掉“自动找歌词”。',
    ],
  }, <String>[
    'ActEvent 新增 hideRecent / hideHist（JSON 欄位 h，位元 1/2）、remind（m）、go（g）。shared = rang/watch，同時出現在最近與歷史。',
    'removeFromRecent / removeFromHistory：另一邊還在就只設旗標，另一邊也已拿掉才進 trash；restore 時兩個旗標清掉。',
    'clearEvents / clearHistory 回傳 undo 函式（_snapshot 存 events、旗標、plays、trash）；showToast 新增 actionLabel/onAction。',
    'unreadHistory 不再算 plays；鈴鐺和 History 分頁小紅點不再看 freshCount（紅框 NEW 還在列上）。',
    '提醒響了：alarm.dart 寫 ref=提醒編號、remind=true；ring_detail_ui.dart 的提醒版沒有「再打開」，只有 Add reminder。',
    'bgToast(go:) 讓影片完成通知可點（go=videos）。設定頁移除自動找歌詞開關（kOnlineLyrics 預設行為不變，使用者目前關不掉）。',
    '新 i18n：act_rem_gone / act_rem_there / act_cleared / act_undo。新 test_v279.py。',
  ]),
  UpdateNote('2.7.8', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Notes in the Calendar day list no longer show the folder icon.',
    ],
    'zh_TW': <String>[
      '行事曆當天的筆記不再顯示資料夾（分頁）圖示。',
    ],
    'zh_CN': <String>[
      '日历当天的笔记不再显示文件夹（分页）图标。',
    ],
  }, <String>[
    'NoteCard(showGroup: false) 只在 calendar_tab.dart 使用；Notes 分頁維持顯示。',
  ]),
  UpdateNote('2.7.7', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Small dots now work like this: Notifications tab = something new in Recent; History tab = something new in History. Open it once and the dot is gone.',
    ],
    'zh_TW': <String>[
      '小紅點規則：Notifications 分頁＝「最近」有新東西；History 分頁＝歷史記錄有新東西。點進去看過就消失。',
    ],
    'zh_CN': <String>[
      '小红点规则：Notifications 分页＝“最近”有新东西；History 分页＝历史记录有新东西。点进去看过就消失。',
    ],
  }, <String>[
    '_hSeenAt（pref act_hseen，第一次執行＝現在）；unreadHistory；markHistorySeen；執行中的倒數、碼錶、背景工作不再亮點。',
  ]),
  UpdateNote('2.7.6', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Notifications order: Alarms, Reminders, Stopwatch, Countdown, then Recent.',
      'Tap a finished countdown to see when it started, how much time was added and when it ended.',
    ],
    'zh_TW': <String>[
      '通知順序：鬧鐘、提醒、碼錶、倒數，最後是最近發生的事。',
      '倒數結束的記錄可以點開，看幾點開始、加了多少時間、幾點結束。',
    ],
    'zh_CN': <String>[
      '通知顺序：闹钟、提醒、秒表、倒数，最后是最近发生的事。',
      '倒数结束的记录可以点开，看几点开始、加了多少时间、几点结束。',
    ],
  }, <String>[
    'countdownCtl.lastRunSteps / snapshotRun()；showCountdownDetail；步驟格式 ms:kind:elapsedMs（s/p/c/x）。舊的倒數記錄沒有明細。',
  ]),
  UpdateNote('2.7.5', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Renaming a song also renames it in History.',
      'History has a new “Alarms & timers” filter.',
    ],
    'zh_TW': <String>[
      '歌改名後，歷史記錄裡的名字也會跟著改。',
      '歷史記錄新增「鬧鐘與計時」篩選。',
    ],
    'zh_CN': <String>[
      '歌改名后，历史记录里的名字也会跟着改。',
      '历史记录新增“闹钟与计时”筛选。',
    ],
  }, <String>[
    'ActivityLog.songRenamed + AppController._syncLog；HistoryFilter.alarmLog=4（rang+watch）。',
  ]),
  UpdateNote('2.7.4', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Fade, Equalizer and Moving bars moved from Settings to the player’s Playback options.',
      'Free: sleep timer and speed 0.75–2×. VIP: fade, equalizer, recording and other speeds (greyed out until VIP).',
    ],
    'zh_TW': <String>[
      '淡入淡出、等化器、跳動長條從設定搬到播放頁的播放選項。',
      '免費：睡眠定時、0.75～2 倍速。VIP：淡入淡出、等化器、錄音和其他速度（沒買會員是灰色的）。',
    ],
    'zh_CN': <String>[
      '淡入淡出、均衡器、跳动长条从设置搬到播放页的播放选项。',
      '免费：睡眠定时、0.75～2 倍速。VIP：淡入淡出、均衡器、录音和其他速度（没买会员是灰色的）。',
    ],
  }, <String>[
    '新增 Feature.record；fx_ui.dart _lockedRows；kVipLockEnabled = kStoreBuild（只有上架版才鎖）；kFreeMinSpeed=0.75、kFreeMaxSpeed=2.0。',
  ]),
  UpdateNote('2.7.3', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'The bell dot only shows for new things.',
    ],
    'zh_TW': <String>[
      '鈴鐺的小紅點只在有新東西時才亮。',
    ],
    'zh_CN': <String>[
      '铃铛的小红点只在有新东西时才亮。',
    ],
  }, <String>[
    'ActivityLog.unread 只算最近的新事件；markSeen 會跟著目前分頁。',
  ]),
  UpdateNote('2.7.2', '', <String, List<String>>{
    'en': <String>[
      'Activity page: History filters, notes groups, alarm ring details (ring, snooze, stop), countdown “+time” buttons, a Reminders section and reminder start dates.',
      'Red NEW boxes for new songs, videos and recordings; favourites and playlist changes are logged.',
      'Stopwatch card with pause/stop, and a detail page for each stopped stopwatch.',
    ],
    'zh_TW': <String>[
      '活動頁：歷史記錄篩選、筆記分組、鬧鐘響鈴明細（響、貪睡、停止）、倒數「+時間」按鈕、提醒區塊和提醒開始日期。',
      '新歌、新影片、新錄音會有紅色 NEW 框；最愛和歌單的變動也會記錄。',
      '碼錶卡片可以暫停、停止，停止後的記錄可以點開看明細。',
    ],
    'zh_CN': <String>[
      '活动页：历史记录筛选、笔记分组、闹钟响铃明细（响、贪睡、停止）、倒数“+时间”按钮、提醒区块和提醒开始日期。',
      '新歌、新视频、新录音会有红色 NEW 框；最爱和歌单的变动也会记录。',
      '秒表卡片可以暂停、停止，停止后的记录可以点开看明细。',
    ],
  }, <String>[
    '大改版：ring_log.dart / ring_detail_ui.dart、watch_log.dart / watch_detail_ui.dart、start-date 提醒（原生 triggerOf + test_trigger.py）、notes groups、Recent 7 天 / Deleted 30 天（現已改 1 天，見 2.7.11）。',
  ]),
];
