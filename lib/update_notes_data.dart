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
  UpdateNote('2.9.14', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'Changed: repeated notices are merged into one.',
      'Changed: cleaner names, filter buttons and info tiles.',
      'Changed: Recordings are now called Voice notes.',
      'Changed: holiday card shows only on detected national holidays.',
      'Changed: restored videos open instead of saying not on this phone.',
      'Removed: the hourglass.',
    ],
    'zh_TW': <String>[
      '修改 - 重複的通知合成一則',
      '修改 - 名字、分類按鈕、資訊欄變整齊',
      '修改 - 錄音改叫聲音筆記',
      '修改 - 節日卡只在偵測到國定假日出現',
      '修改 - 復原後的影片可以直接打開',
      '移除 - 沙漏',
    ],
    'zh_CN': <String>[
      '修改 - 重复的通知合成一则',
      '修改 - 名字、分类按钮、信息栏变整齐',
      '修改 - 录音改叫声音笔记',
      '修改 - 节日卡只在侦测到国定假日出现',
      '修改 - 复原后的视频可以直接打开',
      '移除 - 沙漏',
    ],
  }, <String>[
    'ActivityLog：_mergeKey/_absorb/_tidy，同天同訊息與同類設定更改合併；added 依影片/錄音/相片去重；_noteIds 加鎖。',
    'cleanText 只改顯示；舊 Recording 檔名顯示成聲音筆記。',
    '_showGone 找不到先重讀清單；fileTrash.restore 影片後 videos.load。',
    'greeting 改用 holidays.namesOn；分類晶片改橫向捲動；資訊欄 2×2。',
    '沒在手機測過。',
  ]),
  UpdateNote('2.9.13', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'Changed: the same notice that repeats is now one line with ×3.',
      'Changed: notices with details are one line; tap to see more.',
    ],
    'zh_TW': <String>[
      '修改 - 一樣的通知連續發生，只留一則，後面寫 ×3',
      '修改 - 有明細的通知只寫一行，點開看更多',
    ],
    'zh_CN': <String>[
      '修改 - 一样的通知连续发生，只留一则，后面写 ×3',
      '修改 - 有明细的通知只写一行，点开看更多',
    ],
  }, <String>[
    'ActivityLog.add：同樣的 job 通知（同文字、同 go）10 分鐘內接在最上面那一則後面時，不新增，count+1、at 更新；ActEvent 加 count（存檔 x），at 改成可變。',
    '_eventRow：有明細可點的列標題 1 行，其他 2 行；count>1 顯示「×N」。',
    '沒在手機測過。',
  ]),
  UpdateNote('2.9.12', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'New: failed actions now show a yellow warning and are listed under System.',
      'New: a missed alarm leaves a notice in Notifications.',
      'New: phone storage shown as an hourglass under System; a warning appears when space is almost full.',
    ],
    'zh_TW': <String>[
      '新增 - 失敗的通知改成黃色驚嘆號，放進「系統」',
      '新增 - 錯過的鬧鐘會在「通知」留一則',
      '新增 - 「系統」有手機空間沙漏，空間快滿會提醒',
    ],
    'zh_CN': <String>[
      '新增 - 失败的通知改成黄色感叹号，放进“系统”',
      '新增 - 错过的闹钟会在“通知”留一则',
      '新增 - “系统”有手机空间沙漏，空间快满会提醒',
    ],
  }, <String>[
    'ActEvent.isFail（go==fail，或有原因文字且 go 為空／videos）：eventIn 放全部＋系統，圖示 warning_amber；noteFail 一律 go=fail。',
    '錯過的鬧鐘：AlarmReceiver.showMissed 另外把時間記進 missed_q，ToolsChannel.missedTake 一次拿走清空；alarm.checkFired 呼叫 _noteMissed，記 go==missed（shared，進「通知」）。',
    '手機空間：ToolsChannel.storageInfo（StatFs）→ storage_info.dart；HourglassGlass 畫在系統資訊欄；快滿一天一次記 go==space（shared）。',
    'javatest 加 Environment、StatFs 替身。',
    '沒在手機測過。',
  ]),
  UpdateNote('2.9.11', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'New: every notice and history row now shows the date and the time.',
      'Changed: radio rows are shorter (United States shows as USA).',
    ],
    'zh_TW': <String>[
      '新增 - 通知和歷史的每一列都標日期和時間',
      '修改 - 電台那一列變短（美國顯示 USA）',
    ],
    'zh_CN': <String>[
      '新增 - 通知和历史的每一列都标日期和时间',
      '修改 - 电台那一列变短（美国显示 USA）',
    ],
  }, <String>[
    '新函式 fmtDayClock（月/日 時:分）取代各列的 fmtClock；電台列「The United States Of America」顯示成 USA。',
    '沒在手機測過。',
  ]),
  UpdateNote('2.9.10', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'New: History has a row of days you can swipe sideways (All, Today, Yesterday, 12/24...). Tap a day to see only that day.',
      'Fixed: the Merry Christmas card now shows only on Dec 24 and 25.',
    ],
    'zh_TW': <String>[
      '新增 - 歷史多了一排日期格子，可以往右滑（全部、今天、昨天、12/24…），點一天就只看那天',
      '修改 - 聖誕快樂的祝福卡只在 12/24、12/25 出現',
    ],
    'zh_CN': <String>[
      '新增 - 历史多了一排日期格子，可以往右滑（全部、今天、昨天、12/24…），点一天就只看那天',
      '修改 - 圣诞快乐的祝福卡只在 12/24、12/25 出现',
    ],
  }, <String>[
    'activity_page：_history 多一排 _dayBar（橫向 ListView，dayKeyOf 分天，_hDay 選的那天；null＝照原本的今天／7天分組）。選的那天不在目前分類裡就自動回到全部。',
    'greeting.dart：聖誕祝福改成 12/24～12/25（原本到 12/26）。',
    '沒在手機測過。',
  ]),
  UpdateNote('2.9.9', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'New: sign-in and sign-out are listed under System.',
      'New: an info bar under System shows when you signed in and out, total time signed in, songs played and listening time.',
      'New: an Unread button in History collects everything you have not seen yet.',
    ],
    'zh_TW': <String>[
      '新增 - 登入、登出的通知放進「系統」',
      '新增 - 「系統」上面有資訊欄：登入、登出時間，總共登入多久，聽了幾首歌、聽了多久',
      '新增 - 歷史多了「未讀」按鈕，沒看過的都在這裡',
    ],
    'zh_CN': <String>[
      '新增 - 登录、登出的通知放进“系统”',
      '新增 - “系统”上面有信息栏：登录、登出时间，一共登录多久，听了几首歌、听了多久',
      '新增 - 历史多了“未读”按钮，没看过的都在这里',
    ],
  }, <String>[
    '新檔 acct_stats.dart：acct_login_at／acct_logout_at／acct_total_ms 存 SharedPreferences；account.dart 登入成功、登出時呼叫，並記 go==acct 的通知（HistoryFilter.eventIn：全部＋系統）。',
    '舊的已登入帳號第一次載入時，登入時間從現在開始算。',
    'HistoryFilter.unread=6：e.fresh 的都算未讀；歷史頁多一顆「未讀 · n」。',
    '系統頁上方 _statBar：登入統計＋聽歌首數（media==0 的紀錄）＋總聽歌時間（listenedMs 加總，只算還留著的紀錄）。',
    '精簡版沒有登入，所以只會顯示聽歌的部分。',
    '沒在手機測過。',
  ]),
  UpdateNote('2.9.8', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'Fixed: restoring a deleted video or voice note now works, and no fake "new" notice appears.',
      'Changed: renaming a video or voice note can be changed back.',
      'Changed: lyrics page button now opens Edit song info.',
      'Changed: recordings are now called Voice note.',
      'Fixed: clip names show the time range, like 0.07-0.29.',
      'Fixed: listening time is counted more exactly.',
    ],
    'zh_TW': <String>[
      '修改 - 影片、聲音筆記復原後，不再出現假的新通知',
      '修改 - 影片、聲音筆記改名後可以換回來',
      '修改 - 歌詞頁的按鈕改成打開「編輯歌曲資訊」',
      '修改 - 錄音改叫「聲音筆記」',
      '修改 - 剪輯名字顯示時間，例如 0.07-0.29',
      '修改 - 聽了多久算得更準',
    ],
    'zh_CN': <String>[
      '修改 - 视频、声音笔记恢复后，不再出现假的新通知',
      '修改 - 视频、声音笔记改名后可以换回来',
      '修改 - 歌词页的按钮改成打开“编辑歌曲信息”',
      '修改 - 录音改叫“声音笔记”',
      '修改 - 剪辑名字显示时间，例如 0.07-0.29',
      '修改 - 听了多久算得更准',
    ],
  }, <String>[
    '垃圾桶：錄音通知記的檔名去掉 .m4a（和原生清單一致），find 兩種都比；復原後舊通知顯示 gone_back_t／gone_back_msg。',
    'ActivityLog._noteIds 加 keepOld（影片編號一直記著），復原的影片不再被當成新影片。',
    'noteItemRename 多一個 key（v:影片編號／r:錄音檔名），chg_detail_ui 的 item 類型可換回（renameVideo／recRename）。',
    '聽了多久：controller._listenSync，播放狀態一變就算一次＋每 5 秒算一次；換歌前先結算；電台後回到同一首歌也會記。',
    'prettyName：片段名保留 0.00-0.30，不加日期；「名稱 日期」的錄音名不限 Recording。匯出片段名的冒號換成點。',
    'lyrics_ui：tool_split 按鈕改開 showEditSong，移除 _toolSplit。',
    '還沒做：通知卡上一首／下一首連跳（log 顯示按一次連發多次 by=cmd），要查原生通知命令。',
    '全都沒在手機測過。',
  ]),
  UpdateNote('2.9.7', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'Changed: new names - Voice note, Media, Chime and Clock.',
      'Changed: setting changes, renames and deleted items are listed under System; tap to change back or put back.',
      'Changed: song, artist and file rename notices are tidier.',
      'Changed: widget bell turns red when there is something new.',
      'Fixed: History now shows how long a song was played.',
      'Fixed: clip names are readable, and choosing a part no longer starts the music.',
    ],
    'zh_TW': <String>[
      '修改 - 新名稱：聲音筆記、影音、Chime、Clock',
      '修改 - 換設定、改名、刪除的通知放進「系統」，點開可換回來或復原',
      '修改 - 改歌名、歌手、檔名的通知更好看',
      '修改 - 小工具的鈴鐺有新通知會變紅',
      '修改 - 歷史裡的歌會記聽了多久',
      '修改 - 剪輯名字好讀；選片段時不再自己放音樂',
    ],
    'zh_CN': <String>[
      '修改 - 新名称：声音笔记、影音、Chime、Clock',
      '修改 - 换设置、改名、删除的通知放进“系统”，点开可换回来或恢复',
      '修改 - 改歌名、歌手、文件名的通知更好看',
      '修改 - 小工具的铃铛有新通知会变红',
      '修改 - 历史里的歌会记听了多久',
      '修改 - 剪辑名字好读；选片段时不再自己放音乐',
    ],
  }, <String>[
    '通知分類：HistoryFilter.eventIn，job 且 go==chg、以及 deleted，改成「全部」＋「系統」(lists)。',
    'chg_detail_ui：新增 songTitle／songArtist／item 三種；改歌名、歌手可換回（呼叫 editSong），改檔名只顯示不能換回。頭像文字用 chg_picture，不寫 original。',
    '移到最近刪除的通知：go==trash，steps=[種類,編號,名稱,錄音檔名]，點開走 _showGone（可回復）。',
    '聽了多久：ActivityLog.addPlay 回傳 PlayRecord，controller._recordPlay 把它交給 _onlineRec／_onlineTick（和 Podcast、電台同一個 5 秒計時器）。',
    '小工具鈴鐺：WidgetSync 監聽 ActivityLog，widgetUpdate 多帶 unread，原生換 sl_w_bell_red。',
    '播放次數小視窗：點一列→關掉並 _jumpTo 捲到歷史那一筆（用約略列高，閃框 2.8 秒）；總時間改 act_play_total（mm:ss）。',
    'segmentForSong：載入歌之後立刻 pause，不再一進選片段就播。匯出逾時加 fail_slow 白話。',
    'prettyName 也套在影片列、錄音列；新剪輯建議名時間用「.」不用「:」。',
    '全部都還沒在實機測；小工具鈴鐺、通知分類請優先測。',
  ]),
  UpdateNote('2.9.6', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'New: photos can be deleted.',
      'New: deleted videos, recordings and photos stay in Recently deleted for 30 days.',
      'New: changing the ringtone, language or picture is noted; tap it to change back.',
      'New: tap a played song in History to see when and how long.',
      'Changed: a missing file now shows a box and asks to put it back.',
      'Changed: covers, find artist and profile picture are free.',
    ],
    'zh_TW': <String>[
      '新增 - 相片可以刪除',
      '新增 - 刪掉的影片、錄音、相片放進最近刪除，30 天內可回復',
      '新增 - 換鈴聲、語言、頭像會留通知，點開可換回來',
      '新增 - 點歷史裡聽過的歌，看什麼時候、聽多久',
      '修改 - 檔案不見時跳出對話框，問要不要回復',
      '修改 - 封面、找歌手、頭像改成免費',
    ],
    'zh_CN': <String>[
      '新增 - 照片可以删除',
      '新增 - 删掉的视频、录音、照片放进最近删除，30 天内可恢复',
      '新增 - 换铃声、语言、头像会留通知，点开可换回来',
      '新增 - 点历史里听过的歌，看什么时候、听多久',
      '修改 - 文件不见时跳出对话框，问要不要恢复',
      '修改 - 封面、找歌手、头像改成免费',
    ],
  }, <String>[
    '垃圾桶：trash_files.dart（FileTrash）。影片／相片走系統垃圾桶（原生 trashVideo／trashImage／restore*／deleteImage，沿用 createTrashRequest），清單存在 prefs trash_files；錄音走 App 自己的隱藏資料夾 recordings/.trash（原生 recTrash／recTrashList／recRestore／recPurge，超過 30 天列表時順便清）。最近刪除頁多一段「影片、錄音和相片」。',
    '相片檢視頁加刪除；影片、錄音刪除改成進垃圾桶（刪除會記一則通知）。',
    '點新影片／錄音／相片通知，檔案不在時改跳對話框（在垃圾桶就問要不要回復），不再記失敗通知。',
    'chg_detail_ui.dart：換鈴聲、語言、頭像記一則通知（go=chg，steps 存換之前和現在的值），點開看時間與「從…換成…」，可換回來（鈴聲只能換回上一次從 SoundLife 設的）。',
    'Feature.cover／guess／avatar 不再鎖 VIP；VIP 介紹剩 6 行。歷史裡聽過的歌可點開看開始、結束、聽多久（不含倍速）。',
    '全部都還沒在實機測；垃圾桶動到原生程式，請特別測影片、相片、錄音的刪除與回復。',
  ]),
  UpdateNote('2.9.5', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'Changed: notification card shows the song cover and next alarm.',
      'Changed: new small icon in the status bar.',
    ],
    'zh_TW': <String>[
      '修改 - 通知欄播放卡顯示歌曲封面和下個鬧鐘',
      '修改 - 通知欄換新的小圖示',
    ],
    'zh_CN': <String>[
      '修改 - 通知栏播放卡显示歌曲封面和下个闹钟',
      '修改 - 通知栏换新的小图标',
    ],
  }, <String>[
    '播放通知卡：封面優先用使用者選的封面（檔案在才用），否則用 WaveArt；沒有歌手時，歌手那行改成「SoundLife · 下個鬧鐘 07:30」（nextAlarmLabel，換歌時才更新）。',
    '通知小圖示改 sl_notif_icon（白色音符向量，androidNotificationIcon）。按鈕仍是播放套件固定的三顆，不能多放。沒在實機測。',
  ]),
  UpdateNote('2.9.4', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'New: widget shows your next alarm.',
      'New: bell button on the widget opens Activity.',
      'Fixed: widget previous and next buttons.',
    ],
    'zh_TW': <String>[
      '新增 - 小工具顯示下個鬧鐘',
      '新增 - 小工具鈴鐺，點了打開通知頁',
      '修改 - 小工具上一首、下一首更穩',
    ],
    'zh_CN': <String>[
      '新增 - 小工具显示下个闹钟',
      '新增 - 小工具铃铛，点了打开通知页',
      '修改 - 小工具上一首、下一首更稳',
    ],
  }, <String>[
    '小工具上一首／下一首改成先交給 App 自己處理（跟隨機、重複一樣），App 沒在跑才退回媒體鍵；以前是對整支手機送媒體鍵，可能被別的播放器（例如車子藍牙）接走。',
    '小工具加鈴鐺（帶 soundlight_open_activity 打開 App → takeOpenActivity → 通知頁）和「下個鬧鐘」一行（alarms.nextAlarmAt，只算開著的鬧鐘；每分鐘更新；點它打開鬧鐘頁）。',
    '通知欄播放卡是播放套件做的，不能多放按鈕；沒做。全部沒在實機測。',
  ]),
  UpdateNote('2.9.3', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'Fixed: the app could not be built.',
    ],
    'zh_TW': <String>[
      '修改 - 修好無法安裝的問題',
    ],
    'zh_CN': <String>[
      '修改 - 修好无法安装的问题',
    ],
  }, <String>[
    'backup_extra.dart 的還原設定那段有 Python 式的 if…else 一行寫法，Dart 編譯失敗（2.9.1、2.9.2 都有）。改成大括號，並新增 test_syntax.py 擋這類寫法。',
  ]),
  UpdateNote('2.9.2', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'Changed: failed items now say what and why.',
      'New: renaming a song, artist, video or recording is noted in Activity.',
    ],
    'zh_TW': <String>[
      '修改 - 失敗訊息說明是什麼、為什麼',
      '新增 - 改歌名、歌手、影片、錄音名字會通知',
    ],
    'zh_CN': <String>[
      '修改 - 失败消息说明是什么、为什么',
      '新增 - 改歌名、歌手、影片、录音名字会通知',
    ],
  }, <String>[
    'noteFail 多一個 why：列表標題寫是什麼東西（例如找不到錄音：名字），點開才看原因。已套用：錄音不見了、猜歌手找不到／沒網路、拆不開歌名。',
    'editSong 改歌名、歌手各記一則通知；影片改名、錄音改名（錄音頁和通知頁）、相片改名記「已改名：舊 → 新」。',
    '都還沒在實機測。',
  ]),
  UpdateNote('2.9.1', '2026-12-26', <String, List<String>>{
    'en': <String>[
      'New: quick tour for new users.',
      'New: tap an item in Recent to see details; give back a countdown or reminder.',
      'New: guess artist shows up to 10 names.',
      'Changed: backup and restore now include everything.',
      'Changed: clips, merges and recordings only live in Clip & Merge.',
      'Changed: settings reordered, ringtone picker has playlists, names are shorter.',
    ],
    'zh_TW': <String>[
      '新增 - 新手提示',
      '新增 - 「最近」點進去看詳細，可返還',
      '新增 - 猜歌手最多 10 位',
      '修改 - 備份還原包含全部資料',
      '修改 - 剪輯、合併、錄音只放在 Clip & Merge',
      '修改 - 設定重排、換音效可選歌單、名字變短',
    ],
    'zh_CN': <String>[
      '新增 - 新手提示',
      '新增 - “最近”点进去看详细，可返还',
      '新增 - 猜歌手最多 10 位',
      '修改 - 备份还原包含全部资料',
      '修改 - 剪辑、合并、录音只放在 Clip & Merge',
      '修改 - 设置重排、换音效可选歌单、名字变短',
    ],
  }, <String>[
    '通知頁：鬧鐘開關、取消倒數、刪提醒也進「最近」；滿 24 小時才搬到歷史記錄（兩邊不重複）。ActEvent.shared 加入 go==alarm 的 job。',
    '新增 act_detail_ui.dart：鬧鐘開／關詳細（返回／暫停／重新開始）、倒數取消與提醒刪除可「返還」；鬧鐘響了和倒數結束的詳細也改成同樣按鈕。',
    '每種通知不同圖示顏色（_look）；失敗訊息列表只顯示標題，點開才有原因（去掉原始錯誤字，測試版才多帶）。',
    '長檔名用 prettyName 變短（util.dart）：新影片、新相片、新錄音、新歌、歌曲列表都套用。',
    '剪輯／合併／錄音：用檔案位置和名字認出（looksMadeHere），不顯示在歌曲清單、搜尋、全部歌曲；啟動時自動補進 Clip & Merge。',
    '備份：dumpPrefs 把所有設定（扣掉登入、會員、已另外備份的）都放進備份，還原時歌曲編號自動換新；還原前確認，報告列出全部，設定要重開 App 才生效。',
    '設定頁重排（Rescan 拿掉，改成回到 App 自動找歌，一分鐘最多一次）；換音效用鬧鐘同款選擇視窗（沒有內建鈴聲，因為內建鈴聲不是檔案）。',
    '活動頁分頁改成等寬；日曆彩帶圖示拿掉，節日永遠開著、國家跟手機；Now playing 加 Clear all（強制停止）。',
    '新手提示 onboarding.dart（4 張卡；升級上來的人不會看到；設定裡有「快速導覽」）；超過一個月沒備份在歷史記錄留一則提醒。',
    '沒做：漏響鬧鐘提醒、刪掉的錄音留 30 天（要改原生程式，沒辦法在沒測試的情況下做）。全部都還沒在實機測。',
  ]),
  UpdateNote('2.9.0', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'New: sign in with Google.',
      'New: back up to Google and restore from Google.',
    ],
    'zh_TW': <String>[
      '新增 - 谷歌登入',
      '新增 - 備份到谷歌、從谷歌還原',
    ],
    'zh_CN': <String>[
      '新增 - 谷歌登录',
      '新增 - 备份到谷歌、从谷歌还原',
    ],
  }, <String>[
    '谷歌登入接上 Web 用戶端 ID（config.dart）；帳號頁登入後多一區「Google 雲端備份」。',
    '新增 cloud_backup.dart：用 Drive appDataFolder（只有本 App 看得到）上傳／下載 soundlife_backup.json，沒有新增套件。',
    'backup_ui 拆出 _makeBackup／_applyRestore，檔案備份和雲端備份共用。',
    '精簡版沒有登入，所以看不到這區。',
    '還沒在實機測：請用 ailumeapp 或 paul860928 這兩個測試帳號登入。上架後要再加 Play 的簽章 SHA-1 到 Android 用戶端。',
  ]),
  UpdateNote('2.8.9', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Changed: Settings are tidier.',
      'Changed: new clips show their name.',
      'Changed: alarm records only show under Alarms & timers.',
      'Changed: backup records only show in System history.',
    ],
    'zh_TW': <String>[
      '修改 - 設定頁整理',
      '修改 - 新剪輯顯示名字',
      '修改 - 鬧鐘記錄只放在鬧鐘分頁',
      '修改 - 備份記錄只放在系統歷史',
    ],
    'zh_CN': <String>[
      '修改 - 设置页整理',
      '修改 - 新剪辑显示名字',
      '修改 - 闹钟记录只放在闹钟分页',
      '修改 - 备份记录只放在系统历史',
    ],
  }, <String>[
    '設定頁：拿掉 VIP 區塊（vip_ui 保留給 Tester）；Rescan 移到 General；Change ringtone 放新的 Playback 區塊；Library 區塊移除（settings_library 字串刪掉）。',
    '通知文字：新剪輯／合併／新錄音／新影片帶名字（「New clip: 名字」），新歌那列用目前歌名（改名跟著換）。',
    '鬧鐘／倒數／提醒的 job 通知加 go=\'alarm\'，eventIn 歸 alarmLog，不歸 New。ActKind.backup 不再 shared，只進歷史（System）。',
    '還沒在手機上測過。',
  ]),
  UpdateNote('2.8.8', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'New: failed jobs now say why.',
      'New: history groups by today, 7 days, 30 days; repeats merge.',
      'New: hide repeated radio channels.',
      'New: turning off an alarm or countdown is logged.',
      'Changed: Clear and Undo are buttons now.',
      'Removed: pop-up messages (see Notifications instead).',
    ],
    'zh_TW': <String>[
      '新增 - 失敗會寫原因',
      '新增 - 歷史依今天、7天、30天分組，重複的合併',
      '新增 - 隱藏相同電台',
      '新增 - 關閉鬧鐘、取消倒數會留記錄',
      '修改 - 清除和復原改成按鈕',
      '移除 - 浮出的提示框（改看通知）',
    ],
    'zh_CN': <String>[
      '新增 - 失败会写原因',
      '新增 - 历史按今天、7天、30天分组，重复的合并',
      '新增 - 隐藏相同电台',
      '新增 - 关闭闹钟、取消倒数会留记录',
      '修改 - 清除和撤销改成按钮',
      '移除 - 浮出的提示框（改看通知）',
    ],
  }, <String>[
    '鈴鐺轉圈改 Positioned.fill + Center（正中間）。',
    '失敗原因：原生 noteFail() 分類（space／read／format／other）存 lastErr，channel 方法 lastError；Dart bgFail() 讀取後留 job 通知，第二行（names.first）寫原因。剪歌、合併歌、合併錄音、剪影片、合併影片都用。',
    '歷史記錄：電台／Podcast 每次各一筆；「隱藏相同頻道」開關（_hideSame）。分 今天／7天內／7～30天／30天以上 四組（_bucketed），舊的三組同樣內容合併成 _Group（圖示 ×N，點開展開）。歷史記錄不再自動刪（拿掉 30 天；_maxPlays 800→5000）。',
    'Clear（歷史右上、通知 Recent）與 Undo 改成有框按鈕；Undo 浮在畫面最下面，不蓋分頁。新錄音／影片／相片的視窗改成一列一列（播放、重新命名、打開資料夾）。',
    '關閉／開啟鬧鐘、取消倒數、刪提醒各留一則 job 通知（第二行寫原因）。showToast 預設不顯示（keep:true 才顯示：重複、隨機、影片重複）；失敗類改 noteFail 記通知。',
    '還沒在手機上測過。',
  ]),
  UpdateNote('2.8.7', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'New: backup done notice (tap to see what was saved).',
      'New: sleep timer and holiday greetings in Notifications.',
      'New: alarm name and reason.',
      'New: radio play info and show earlier plays.',
      'Changed: backup now includes reminders, notes and history.',
      'Removed: recording to text.',
    ],
    'zh_TW': <String>[
      '新增 - 備份完成通知（點開看內容）',
      '新增 - 睡眠定時、節日祝福',
      '新增 - 鬧鐘可填名稱和原因',
      '新增 - 電台播放資訊、顯示之前播的',
      '修改 - 備份補上提醒、筆記、歷史',
      '移除 - 錄音轉文字',
    ],
    'zh_CN': <String>[
      '新增 - 备份完成通知（点开看内容）',
      '新增 - 睡眠定时、节日祝福',
      '新增 - 闹钟可填名称和原因',
      '新增 - 电台播放资讯、显示之前播的',
      '修改 - 备份补上提醒、笔记、历史',
      '移除 - 录音转文字',
    ],
  }, <String>[
    '移除錄音轉文字（rec_text.dart、原生 stt*、RecognitionService queries、stt_ 字串）。',
    '歷史記錄：System 分頁（原 Favourites & playlists）加備份／還原（ActKind.backup）與更新通知；電台不再只留最新一筆（<3 秒的誤點才拿掉），「顯示之前播的」收合；每筆電台／Podcast 有資訊按鈕（次數、分鐘、天數、各次時間，被點那筆高亮）；「2 new songs」點哪首都跳播放／改名／資料夾。',
    '備份加 extras（backup_extra.dart）：筆記、筆記分頁、電台、追蹤節目、通知和聽歌紀錄；修正 planAlarms 掉了 date／note／rem 所以提醒沒還原；備份通知可點開看項目。',
    '通知頁：睡眠定時（PlaybackFx 記開始時間，結束留 ActKind.sleep）、節日卡（greeting.dart，固定日期，美國才有感恩節和 7/4）、進度條移到最上面、App 更新後留一則（last_app_ver）。倒數時間一到 checkEnd 立刻留通知，響鈴那邊只補明細。',
    '鬧鐘加 name（note 當「原因」）。拿掉右上 Clear；Cleared/Undo 改浮在上面（Stack + Positioned）。上架版隱藏播放日誌。',
    '還沒在手機上測過。',
  ]),
  UpdateNote('2.8.6', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Changed: turn into text works better.',
    ],
    'zh_TW': <String>[
      '修改 - 錄音轉文字改善',
    ],
    'zh_CN': <String>[
      '修改 - 录音转文字改善',
    ],
  }, <String>[
    '辨識器聽不到字（error 7/6）時，離線辨識器改試一般辨識器；仍沒字時提示後面加代碼（nomatch:dev / nomatch:std）方便除錯。',
  ]),
  UpdateNote('2.8.5', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'New: turn a recording into text.',
      'Changed: Playback log is hidden in the Play Store version.',
    ],
    'zh_TW': <String>[
      '新增 - 錄音轉成文字',
      '修改 - 上架版隱藏播放記錄',
    ],
    'zh_CN': <String>[
      '新增 - 录音转成文字',
      '修改 - 上架版隐藏播放记录',
    ],
  }, <String>[
    '錄音 ⋮ > 轉成文字（rec_text.dart）：用手機內建 SpeechRecognizer（Android 13+，優先 on-device），原生 sttPrepare 解碼成 16kHz 單聲道 PCM 暫存檔，Dart 每 20 秒一段呼叫 sttChunk，最後接起來；結果存在 SharedPreferences（rec_texts，最多 60 筆），可複製、存檔、重做。',
    'patch_android.py 加 RecognitionService 的 queries。播放記錄只在非上架版顯示（kShowTestPanel）。',
    '還沒在手機上測過：不同手機的辨識器對 AUDIO_SOURCE 支援不一，可能會失敗。',
  ]),
  UpdateNote('2.8.4', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Changed: ready for the Google Play friends test version.',
    ],
    'zh_TW': <String>[
      '修改 - 準備好 Google Play 朋友測試版',
    ],
    'zh_CN': <String>[
      '修改 - 准备好 Google Play 朋友测试版',
    ],
  }, <String>[
    '套件名稱 com.ailume.soundlife（release.yml 的 SOUNDLIGHT_APP_ID）。新增 kFriendsBuild（--dart-define=SOUNDLIGHT_FRIENDS=true）：上架版但 VIP 鎖不開（kVipLockEnabled = kStoreBuild && !kFriendsBuild），開始收費時拿掉。',
    '上傳金鑰另外給（4 個 GitHub Secrets）。App 功能沒變。',
  ]),
  UpdateNote('2.8.3', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'New: Notifications show the song that is playing now, with a play/pause button.',
      'Changed: tap a playing podcast or radio in History to pause it; no duplicate history entry.',
      'Changed: in Calendar the Add buttons are above the day list.',
    ],
    'zh_TW': <String>[
      '新增 - 通知頁最上面顯示正在播放的歌，可播放、暫停',
      '修改 - 歷史記錄點正在播的 Podcast、電台會暫停，不再多一筆記錄',
      '修改 - 行事曆的新增按鈕移到當天清單上面',
    ],
    'zh_CN': <String>[
      '新增 - 通知页最上面显示正在播放的歌，可播放、暂停',
      '修改 - 历史记录点正在播的播客、电台会暂停，不再多一条记录',
      '修改 - 日历的新增按钮移到当天清单上面',
    ],
  }, <String>[
    '通知頁加 _nowPlaying（app.current + playingStream）。歷史記錄 _playHistory：已是目前播放的同一個 id 就切換暫停／播放，不重連、不新增歷史。',
    '行事曆：三個新增按鈕移到日期標題下、當天清單上面。',
    '還沒在手機上測過。',
  ]),
  UpdateNote('2.8.2', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Changed: tapping a new video, recording or photo in History shows its info, with a Rename button.',
      'Changed: merged and clipped files show "New merged…" or "New clip" instead of a long name.',
      'Changed: History filters rearranged; Songs are now separate from Podcasts & Radio.',
      'Changed: long-press a recording to select many.',
      'Fixed: finished video merges no longer show twice.',
    ],
    'zh_TW': <String>[
      '修改 - 歷史記錄點新影片、錄音、相片會先看資訊，裡面有「改名」按鈕',
      '修改 - 合併和剪輯出來的檔案顯示「新的合併…」「新的剪輯」，不再顯示長檔名',
      '修改 - 歷史記錄分類重新排列，歌曲和 Podcast、電台分開',
      '修改 - 錄音長按就可以多選',
      '修正 - 影片合併完成不再出現兩筆',
    ],
    'zh_CN': <String>[
      '修改 - 历史记录点新视频、录音、照片会先看信息，里面有“改名”按钮',
      '修改 - 合并和剪辑出来的文件显示“新的合并…”“新的剪辑”，不再显示长文件名',
      '修改 - 历史记录分类重新排列，歌曲和播客、电台分开',
      '修改 - 录音长按就可以多选',
      '修正 - 视频合并完成不再出现两条',
    ],
  }, <String>[
    '歷史記錄點新檔案一律開資訊視窗（_fileInfo 多 rename 參數，點開就 markRead）。',
    '合併／剪輯做好後 ActivityLog.markMade 記標記，新檔被發現時（_noteNewSongs、_noteNewVideos）標題改用 act_made_* 文字；改歌名不會蓋掉。',
    '影片合併／剪輯成功不再記 job 通知（只跳提示）。分類新增 HistoryFilter.songs；錄音列表加 onLongPress 進多選。',
    '全部都還沒在手機上測過。',
  ]),
  UpdateNote('2.8.1', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'New: national holidays in the Calendar (party icon, top right).',
      'New: merge voice recordings.',
      'New: the bell is on the player page and song lists too.',
      'New: rename or see info of new videos, recordings and photos in History; see which songs were added to a playlist.',
      'New: reminders can be edited.',
      'Changed: Notifications only show time things; Playback options in two groups; small fixes.',
    ],
    'zh_TW': <String>[
      '新增 - 行事曆國定假日（右上角慶祝圖示）',
      '新增 - 錄音可以合併',
      '新增 - 播放頁和歌單頁也有通知鈴鐺',
      '新增 - 歷史記錄的新影片、錄音、相片可改名字、看資訊；加入歌單可看是哪些歌',
      '新增 - 提醒可以修改',
      '修改 - 通知只留時間相關的；播放選項分兩組；其他小調整',
    ],
    'zh_CN': <String>[
      '新增 - 日历国定假日（右上角庆祝图标）',
      '新增 - 录音可以合并',
      '新增 - 播放页和歌单页也有通知铃铛',
      '新增 - 历史记录的新视频、录音、照片可改名字、看信息；加入歌单可看是哪些歌',
      '新增 - 提醒可以修改',
      '修改 - 通知只留时间相关的；播放选项分两组；其他小调整',
    ],
  }, <String>[
    '新增 - 國定假日、錄音合併、歷史記錄點開看資訊、提醒可修改、鈴鐺加到更多頁面',
    '修改 - 通知只留時間的、歷史分類改兩排、小紅點、復原位置、播放選項分組、貪睡總時間、新鬧鐘預設時間',
    '注意 - 手機沒有實際測過；假日要連網，台灣用另一個來源，資料不齊時會顯示「沒有假日資料」',
  ]),
  UpdateNote('2.8.0', '2026-12-25', <String, List<String>>{
    'en': <String>[
      'Fixed songs that freeze on “loading”: a frozen song restarts after 2 seconds.',
      'Songs with different file types now switch smoothly.',
      'The Notifications page has a new look.',
      'Radio: Thai added.',
    ],
    'zh_TW': <String>[
      '修好歌卡在「載入中」：卡住 2 秒就重新載入',
      '前後兩首檔案格式不同時，換歌更順',
      '通知頁換新外觀',
      '電台：新增泰語',
    ],
    'zh_CN': <String>[
      '修好歌卡在“载入中”：卡住 2 秒就重新载入',
      '前后两首文件格式不同时，换歌更顺',
      '通知页换新外观',
      '电台：新增泰语',
    ],
  }, <String>[
    '修正 - 歌卡住會自動重新播放',
    '修改 - 前後兩首格式不同時，換歌更順',
    '修改 - 通知頁換新外觀',
    '新增 - 電台泰文',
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
