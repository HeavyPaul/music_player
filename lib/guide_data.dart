// 使用說明書的內容（自動產生，請不要直接修改）。
// 要改內容：改 v4dev/guide_src.py，再執行 python3 gen_guide.py。
// 英文、繁體中文、簡體中文各一份；其他語言暫時顯示英文。

class GuideSection {
  const GuideSection(this.id, this.title, this.lines);
  final String id;
  final String title;
  final List<String> lines;
}

const Map<String, List<GuideSection>> kGuide = <String, List<GuideSection>>{
  'en': <GuideSection>[
    GuideSection('basics', 'The basics', <String>[
      'play|Tap a song to play it.',
      'more|⋮ next to a song = more options (queue, playlist, ringtone, edit, delete).',
      'select|Long-press a song = select many songs at once (the heart there adds them to Favourites, or removes them if they are all in it).',
      'search|Search your songs.',
      'bell|Bell = activity: running jobs, countdown (tap a + chip to add time) and stopwatch (pause or stop it there; a stopped one goes to Recent, tap it to see every start, pause and stop time), alarms and coming reminders with a live countdown, and when alarms rang (tap one to see when you snoozed and stopped it, and to set it again; a finished countdown shows when it started, how long it was and how much time you added). The “History” tab has new songs, videos and recordings with a red NEW box (tap it once to rename and jump to the folder; later taps play the song or open the folder), songs you added to or removed from Favourites or playlists, and podcasts and radio (tap a podcast to resume). Alarms and timers that rang are in History too (the Alarms & timers chip). If you rename a song, its name changes in History as well. Use the chips on top to filter. Lists are grouped by Today / Yesterday, and things that arrived since you last opened this page have a soft colour glow. ✕ deletes one. Alarm records leave Recent after 1 day but stay in History for 30 days; deleted things are kept for 30 days in the trash button inside History so you can restore them.',
      'account|Your picture (top left) = account, VIP and backup.',
    ]),
    GuideSection('player', 'Player buttons', <String>[
      'heart|Heart = add to Favourites.',
      'shuffle|Shuffle = random order.',
      'repeat|Repeat = tap to switch: all songs, this song, off.',
      'next|Next song. Left of Play = previous song.',
      'speed|Playback = speed (0.75× to 2× is free, other speeds are VIP), sleep timer (free), fade, equalizer, voice recorder and moving bars (fade, equalizer and recorder are VIP; they are only here, not in Settings) (the music keeps playing; tap the red microphone on the player to stop).',
      'cut|Section = play or save just one part of a song.',
      'queue|Queue = what plays next. Drag to reorder.',
    ]),
    GuideSection('lyrics', 'Lyrics', <String>[
      'lyrics|Lyrics = found automatically on the internet.',
      'edit|Edit = type or paste your own lyrics.',
      'share|Share lyrics as picture = VIP.',
    ]),
    GuideSection('songs', 'Fix and manage songs', <String>[
      'edit|Edit song info = change name, artist or cover.',
      'split|Split name = turns “Artist - Name” into artist + name.',
      'guess|Guess artist = looks the artist up from the name (VIP).',
      'ringtone|Set as ringtone = VIP.',
      'delete|Delete = goes to Recently deleted for about 30 days.',
    ]),
    GuideSection('clips', 'Clips and merge', <String>[
      'cut|Section → save as a clip, or turn it into a new song.',
      'merge|Select 2 or more songs → Merge = one new song.',
    ]),
    GuideSection('alarm', 'Alarm', <String>[
      'alarm|Alarm tab = add alarms. Free for everyone.',
      'timer|Sleep timer, Countdown and Stopwatch show a live number in the notification bar.',
      'event|Bell > Calendar = live clock and month view with your reminders. Tap a day to add an alarm (just that day), a reminder (once, every day or on chosen weekdays, starting from a date you pick; your voice, a song or a sound) or a note.',
      'note|Bell > Notes = write or record what happened and when. Use the chips on top to make groups, and the folder icon on a note to move it into one.',
      'timer|Countdown and Stopwatch are in the same tab.',
    ]),
    GuideSection('more', 'More', <String>[
      'radio|Radio and Podcasts = top of the Music tab. Tap News, Sports, Sleep, Christmas… or a language to find stations.',
      'video|Videos, photos and recordings = Videos tab.',
      'backup|Settings → Backup = save everything, restore on a new phone.',
      'vip|VIP = no limits plus extra tools. Account → Restore purchase if it is missing.',
    ]),
  ],
  'zh_TW': <GuideSection>[
    GuideSection('basics', '基本操作', <String>[
      'play|點一首歌就會播放。',
      'more|歌曲旁的 ⋮ = 更多功能（佇列、歌單、鈴聲、編輯、刪除）。',
      'select|長按一首歌 = 一次選很多首（那裡的愛心可以一次加入我的最愛；全部都已經是最愛時，再按一次就是取消）。',
      'search|搜尋歌曲。',
      'bell|鈴鐺 = 活動：進行中的工作、倒數（點 + 按鈕可加時間）和碼錶（可在這裡暫停或停止，停止後會放在「最近」，點開看每次開始、暫停、停止的時間）、鬧鐘和接下來的提醒（會跳秒的倒數），還有鬧鐘什麼時候響了（點一下可看貪睡和停止的時間，也可再設定同樣的鬧鐘；倒數結束的記錄可看幾點開始、設多久、加了多少時間）。「歷史記錄」分頁有新歌、新影片、新錄音（有紅色小框，點一下可改名字並跳到資料夾，之後點歌是播放，點影片或錄音是打開資料夾）、加入或移出我的最愛和歌單的歌，還有 Podcast 和電台（點 Podcast 可接著聽）。鬧鐘、倒數、提醒響過的記錄在歷史記錄裡也看得到（「鬧鐘和計時」標籤）；歌改了名字，歷史記錄裡的名字也會跟著改。上面的小標籤可以篩選。清單依今天、昨天分組，上次打開之後才新來的會有淡淡的顏色。✕ 刪一筆。鬧鐘紀錄在「最近」放 1 天，歷史記錄留 30 天；刪掉的東西放在歷史記錄裡的垃圾桶按鈕，保留 30 天，可以復原。',
      'account|左上角頭像 = 帳號、VIP、備份。',
    ]),
    GuideSection('player', '播放畫面的按鈕', <String>[
      'heart|愛心 = 加入我的最愛。',
      'shuffle|隨機播放 = 亂數順序。',
      'repeat|重複 = 每按一下切換：整份清單、這首歌、不重複。',
      'next|下一首。播放鍵左邊 = 上一首。',
      'speed|播放設定 = 速度（0.75～2 倍免費，其他速度要會員）、睡眠定時（免費）、淡入淡出、等化器、錄音和跳動長條（淡入淡出、等化器、錄音要會員；只在這裡，設定裡沒有）（音樂照常播放；點播放畫面上的紅色麥克風就停止）。',
      'cut|選片段 = 只播放或儲存歌曲的某一段。',
      'queue|佇列 = 接下來要播什麼，可以拖曳換順序。',
    ]),
    GuideSection('lyrics', '歌詞', <String>[
      'lyrics|歌詞 = 自動上網找。',
      'edit|編輯 = 自己輸入或貼上歌詞。',
      'share|歌詞圖片分享 = VIP。',
    ]),
    GuideSection('songs', '修改與管理歌曲', <String>[
      'edit|編輯歌曲資訊 = 改歌名、歌手、封面。',
      'split|拆分歌名 = 把「歌手 - 歌名」拆成歌手和歌名。',
      'guess|猜歌手 = 用歌名上網查歌手（VIP）。',
      'ringtone|設為鈴聲 = VIP。',
      'delete|刪除 = 會放在「最近刪除」約 30 天。',
    ]),
    GuideSection('clips', '片段與合併', <String>[
      'cut|選片段 → 存成片段，或剪成新歌。',
      'merge|選兩首以上 → 合併 = 變成一首新歌。',
    ]),
    GuideSection('alarm', '鬧鐘', <String>[
      'alarm|鬧鐘分頁 = 新增鬧鐘，所有人免費。',
      'timer|睡眠定時、倒數、碼表都會在通知欄顯示會跳的數字。',
      'event|鈴鐺 > 行事曆 = 會跳秒的時鐘和月曆，顯示提醒。點某一天可新增鬧鐘（只響那一天）、提醒（只一次、每天或每週指定星期，可選從哪天開始；用你錄的聲音、歌或內建聲音）或筆記。',
      'note|鈴鐺 > 筆記 = 記下什麼時候發生什麼事，可打字或錄聲音。上面的小標籤可新增分頁，筆記上的資料夾圖示可把它移進分頁。',
      'timer|倒數和碼錶也在同一個分頁。',
    ]),
    GuideSection('more', '其他', <String>[
      'radio|電台和 Podcast = 「音樂」頁最上面。點新聞、體育、助眠、聖誕…或語言就能找電台。',
      'video|影片、照片、錄音 = 「影片」分頁。',
      'backup|設定 → 備份 = 全部存起來，換新手機時還原。',
      'vip|VIP = 沒有限制，還有更多工具。沒顯示時：帳號 → 還原購買。',
    ]),
  ],
  'zh_CN': <GuideSection>[
    GuideSection('basics', '基本操作', <String>[
      'play|点一首歌就会播放。',
      'more|歌曲旁的 ⋮ = 更多功能（队列、歌单、铃声、编辑、删除）。',
      'select|长按一首歌 = 一次选很多首（那里的爱心可以一次加入我的收藏；全部都已经收藏时，再点一下就是取消）。',
      'search|搜索歌曲。',
      'bell|铃铛 = 活动：进行中的工作、倒数（点 + 按钮可加时间）和秒表（可在这里暂停或停止，停止后会放在“最近”，点开看每次开始、暂停、停止的时间）、闹钟和接下来的提醒（会跳秒的倒数），还有闹钟什么时候响了（点一下可看贪睡和停止的时间，也可再设定同样的闹钟；倒计时结束的记录可看几点开始、设多久、加了多少时间）。“历史记录”分页有新歌、新视频、新录音（有红色小框，点一下可改名字并跳到文件夹，之后点歌是播放，点视频或录音是打开文件夹）、加入或移出我的收藏和歌单的歌，还有 Podcast 和电台（点 Podcast 可接着听）。闹钟、倒计时、提醒响过的记录在历史记录里也看得到（“闹钟和计时”标签）；歌改了名字，历史记录里的名字也会跟着改。上面的小标签可以筛选。清单按今天、昨天分组，上次打开之后才新来的会有淡淡的颜色。✕ 删一条。闹钟记录在“最近”放 1 天，历史记录留 30 天；删掉的东西放在历史记录里的垃圾桶按钮，保留 30 天，可以恢复。',
      'account|左上角头像 = 账号、VIP、备份。',
    ]),
    GuideSection('player', '播放画面的按钮', <String>[
      'heart|爱心 = 加入我的收藏。',
      'shuffle|随机播放 = 乱序。',
      'repeat|重复 = 每点一下切换：整份清单、这首歌、不重复。',
      'next|下一首。播放键左边 = 上一首。',
      'speed|播放设置 = 速度（0.75～2 倍免费，其他速度要会员）、睡眠定时（免费）、淡入淡出、均衡器、录音和跳动长条（淡入淡出、均衡器、录音要会员；只在这里，设置里没有）（音乐照常播放；点播放画面上的红色麦克风就停止）。',
      'cut|选片段 = 只播放或保存歌曲的某一段。',
      'queue|队列 = 接下来要播什么，可以拖动换顺序。',
    ]),
    GuideSection('lyrics', '歌词', <String>[
      'lyrics|歌词 = 自动上网找。',
      'edit|编辑 = 自己输入或粘贴歌词。',
      'share|歌词图片分享 = VIP。',
    ]),
    GuideSection('songs', '修改与管理歌曲', <String>[
      'edit|编辑歌曲信息 = 改歌名、艺人、封面。',
      'split|拆分歌名 = 把“歌手 - 歌名”拆成歌手和歌名。',
      'guess|猜歌手 = 用歌名上网查歌手（VIP）。',
      'ringtone|设为铃声 = VIP。',
      'delete|删除 = 会放在“最近删除”约 30 天。',
    ]),
    GuideSection('clips', '片段与合并', <String>[
      'cut|选片段 → 保存为片段，或剪成新歌。',
      'merge|选两首以上 → 合并 = 变成一首新歌。',
    ]),
    GuideSection('alarm', '闹钟', <String>[
      'alarm|闹钟分页 = 新增闹钟，所有人免费。',
      'timer|睡眠定时、倒数、码表都会在通知栏显示会跳的数字。',
      'event|铃铛 > 日历 = 会跳秒的时钟和月历，显示提醒。点某一天可新增闹钟（只响那一天）、提醒（只一次、每天或每周指定星期，可选从哪天开始；用你录的声音、歌或内置声音）或笔记。',
      'note|铃铛 > 笔记 = 记下什么时候发生什么事，可打字或录声音。上面的小标签可新增分页，笔记上的文件夹图标可把它移进分页。',
      'timer|倒计时和秒表也在同一个分页。',
    ]),
    GuideSection('more', '其他', <String>[
      'radio|电台和播客 = “音乐”页最上面。点新闻、体育、助眠、圣诞…或语言就能找电台。',
      'video|视频、照片、录音 = “视频”分页。',
      'backup|设置 → 备份 = 全部保存起来，换新手机时恢复。',
      'vip|VIP = 没有限制，还有更多工具。没显示时：账号 → 恢复购买。',
    ]),
  ],
};

/// 這個語言有沒有自己的說明書（沒有的話會顯示英文）。
bool guideHas(String code) => kGuide.containsKey(code);

List<GuideSection> guideFor(String code) => kGuide[code] ?? kGuide['en']!;
