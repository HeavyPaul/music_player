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
      'select|Long-press a song = select many songs at once.',
      'search|Search your songs.',
      'bell|Bell = activity: running jobs, alarms (switch one off here), new and deleted songs, when alarms rang, and your history (songs, podcasts, radio; tap a podcast to resume, ✕ to delete one).',
      'account|Your picture (top left) = account, VIP and backup.',
    ]),
    GuideSection('player', 'Player buttons', <String>[
      'heart|Heart = add to Favourites.',
      'shuffle|Shuffle = random order.',
      'repeat|Repeat = tap to switch: all songs, this song, off.',
      'next|Next song. Left of Play = previous song.',
      'speed|Playback = speed (0.1× to 5×; below 0.75× is VIP), sleep timer, fade, equalizer, voice recorder.',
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
      'event|Bell > Calendar = live clock and month view with your alarms and reminders. Tap a day to add a reminder (your voice, deleted after it rings, or a song).',
      'note|Bell > Notes = write or record what happened and when.',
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
      'select|長按一首歌 = 一次選很多首。',
      'search|搜尋歌曲。',
      'bell|鈴鐺 = 活動：進行中的工作、鬧鐘（可直接關掉）、新增和刪除的歌，鬧鐘什麼時候響了，還有歷史記錄（歌、Podcast、電台；點 Podcast 可接著聽，✕ 刪一筆）。',
      'account|左上角頭像 = 帳號、VIP、備份。',
    ]),
    GuideSection('player', '播放畫面的按鈕', <String>[
      'heart|愛心 = 加入我的最愛。',
      'shuffle|隨機播放 = 亂數順序。',
      'repeat|重複 = 每按一下切換：整份清單、這首歌、不重複。',
      'next|下一首。播放鍵左邊 = 上一首。',
      'speed|播放設定 = 速度（0.1～5 倍，慢過 0.75 倍要會員）、睡眠定時、淡入淡出、等化器、錄音。',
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
      'event|鈴鐺 > 行事曆 = 會跳秒的時鐘和月曆，顯示鬧鐘和提醒。點某一天可新增提醒（你錄的聲音響完自動刪掉，或一首歌）。',
      'note|鈴鐺 > 筆記 = 記下什麼時候發生什麼事，可打字或錄聲音。',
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
      'select|长按一首歌 = 一次选很多首。',
      'search|搜索歌曲。',
      'bell|铃铛 = 活动：进行中的工作、闹钟（可直接关掉）、新增和删除的歌，闹钟什么时候响了，还有历史记录（歌、Podcast、电台；点 Podcast 可接着听，✕ 删一条）。',
      'account|左上角头像 = 账号、VIP、备份。',
    ]),
    GuideSection('player', '播放画面的按钮', <String>[
      'heart|爱心 = 加入我的收藏。',
      'shuffle|随机播放 = 乱序。',
      'repeat|重复 = 每点一下切换：整份清单、这首歌、不重复。',
      'next|下一首。播放键左边 = 上一首。',
      'speed|播放设置 = 速度（0.1～5 倍，慢过 0.75 倍要会员）、睡眠定时、淡入淡出、均衡器、录音。',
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
      'event|铃铛 > 日历 = 会跳秒的时钟和月历，显示闹钟和提醒。点某一天可新增提醒（你录的声音响完自动删掉，或一首歌）。',
      'note|铃铛 > 笔记 = 记下什么时候发生什么事，可打字或录声音。',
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
