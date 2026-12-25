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
    GuideSection('start', 'Getting started', <String>[
      'The first time you open Soundlight, allow access to your music. If you tapped “Don’t allow”, open Android Settings → Apps → Soundlight → Permissions and allow Music and audio.',
      'Your songs show up in the Songs tab. Songs missing? Pull down on the list, or go to Settings → Library → Rescan library.',
      'The bottom bar has Music, Videos, Playlist and Alarm. At the top of Music you can switch between Songs, Radio and Podcasts.',
      'Top right: Search and Settings. Top left: your picture opens your Account (membership, backup and restore purchase).',
    ]),
    GuideSection('music', 'Playing music', <String>[
      'Tap a song to play it. The list you tapped from becomes your queue, so the next songs follow in order.',
      'Play all plays the list from the top. Shuffle plays it in random order.',
      'The sort button at the top right of the list (it shows Name) lets you sort by Name, Artist or Recently added.',
      'Tap ⋮ on a song for more: Queue, Add to playlist, Play only a section, Add to favourites, Share, Search on YouTube, Set as ringtone, Edit song info, Song info and Delete.',
      'To pick many songs, tap the checklist icon or long-press a song. The buttons at the bottom let you Play next, open the Queue, add to a Playlist, Favourite, Merge or Delete them.',
    ]),
    GuideSection('player', 'The player screen', <String>[
      'Tap the small player at the bottom to open the full player. Tap the arrow at the top left to close it.',
      'Use the big buttons to play or pause and to go to the previous or next song. Shuffle is at the bottom left. Tap Repeat (bottom right) to switch between off, repeat all songs and repeat this song.',
      'Drag the progress bar to jump to another part. Tap the heart to add the song to Favourites.',
      'Next to the song name: Send to a friend (shares the music file) and Search on YouTube.',
      'The row at the bottom: Cover / Lyrics (switch between the picture and the lyrics), Playback (speed, sleep timer, fade between songs, equalizer), Section, Queue, Play next and Playlist.',
    ]),
    GuideSection('queue', 'Queue and Play next', <String>[
      'Play next puts a song right after the one that is playing. Do it on several songs and they play in the order you picked them.',
      'Open the Queue (from the player, or ⋮ → Queue) to see what is coming. Drag to reorder, tap Remove to take a song out, or Clear to empty the list.',
      'Free plan: up to 2 songs in the queue. VIP: as many as you like.',
    ]),
    GuideSection('lists', 'Playlists and favourites', <String>[
      'The Playlist tab has Favourites, Recently played, Most played, Recently added, Clips, Recently deleted and your own playlists.',
      'Tap the heart on any song to add it to Favourites.',
      'Create new playlist makes a playlist. Add songs with ⋮ → Add to playlist, or open the playlist and tap Add songs.',
      'Deleting a playlist never deletes your songs.',
    ]),
    GuideSection('lyrics', 'Lyrics', <String>[
      'Open the player and tap Lyrics. Soundlight looks for lyrics online automatically, using the song name, artist and length (you can turn this off in Settings → Lyrics). Synced lyrics follow the music.',
      'Under the lyrics: Search (find another version), Edit or Write (type or paste your own), Lyrics style (size and colour), Share lyrics as picture (VIP) and Remove.',
      'Lines that start with a time, like [01:23.45], follow the music.',
      'Lyrics you write are kept on your phone and included in backups.',
    ]),
    GuideSection('section', 'Play a section and make clips', <String>[
      'In the player, tap Section to hear only one part of a song. Set Start and End by dragging the sliders or tapping a time to type it. Then choose Repeat section or Play once.',
      'Save section as a clip keeps it in Playlist → Clips. Free plan: clips up to 30 seconds, and 2 clips are kept (a new one replaces your oldest). VIP: any length, as many as you like.',
      'Clip into a new song makes a real new song from the section, in the background. It appears in the “Clip & Merge” playlist and in the Music/My Clip&Merge folder, and it is hidden from the Songs list. Free plan: 2 clip songs at a time.',
      'A saved clip can also be turned into a new song from the Clips list. Sharing a clip as an audio file is a VIP feature.',
    ]),
    GuideSection('merge', 'Merge songs and cut videos', <String>[
      'Long-press a song to start selecting, tick two or more songs, tap Merge and name the new song. The songs are joined in the order shown, the originals stay as they are, and the new song is saved in Music/My Clip&Merge.',
      'Merging runs in the background. You can keep using the app, and you get a notification when it is done.',
      'Free plan: 1 merge a day. VIP: unlimited.',
      'Videos: select two or more videos that have the same format and tap Merge. To keep just one part of a video, open it and tap Cut video (VIP).',
    ]),
    GuideSection('edit', 'Edit song info', <String>[
      'Tap ⋮ → Edit song info to change the song name, artist or cover picture (your own cover is a VIP feature).',
      'This only changes how the song looks in Soundlight. The file on your phone is not changed. Leave a field empty to go back to the original.',
      'Split “Artist - Name” automatically fixes titles like “Polo G - Partin Ways”. Guess artist from title (VIP) looks the artist up online.',
      'The same two tools are under the lyrics on the player screen (Split name and Guess artist). To fix many songs at once, use Settings → Library → Find missing artists (VIP).',
    ]),
    GuideSection('media', 'Videos, photos and recordings', <String>[
      'The Videos button in the bottom bar opens three tabs: Videos, Photos and Recordings.',
      'Tap a video to watch it. In the video player you can change the speed, rotate the screen and repeat the video.',
      'Long-press a video to select several, then merge or delete them.',
      'Record video and Photo open the camera. Videos are saved in Movies/Soundlight Clips (some phones keep them in the camera app’s own folder) and photos in Pictures/Soundlight.',
      'Recordings: tap Start recording to record your voice. Recordings stay inside Soundlight and do not appear in your songs.',
      'If only some of your videos show up, allow access to all videos in Android Settings.',
    ]),
    GuideSection('online', 'Radio and podcasts', <String>[
      'In Music, switch to Radio to search stations by name or style, or pick one from Popular stations. Tap Save station to keep it in My stations.',
      'Switch to Podcasts to search for a show or paste its RSS link. Tap Follow, then tap an episode to play it. Soundlight remembers where you stopped.',
      'Radio and podcasts are streamed, not downloaded, and use mobile data when you are not on Wi-Fi.',
    ]),
    GuideSection('alarm', 'Alarm, countdown and stopwatch', <String>[
      'The Alarm button in the bottom bar opens three tabs: Alarm, Countdown and Stopwatch. Alarms are free for everyone.',
      'Tap Add alarm. Choose the time, how often it repeats (Once, Every day, Weekdays, Weekends or the days you pick), the sound (Morning tunes, your own music, a saved clip or the phone’s alarm sound) and the wake-up screen. “Start quiet, get louder” raises the volume slowly, and you can choose the snooze length.',
      'To make sure alarms never miss: allow notifications, allow exact alarms, and set Soundlight’s battery use to Unrestricted. If something is wrong, an Alarm check card appears with a Fix button.',
      'Countdown: tap a time to start. It rings when time is up, even if the phone is locked. Stopwatch: Start, Pause, Resume and Stop.',
      'Long-press the “Alarm” title to open Test alarm (rings in 10 seconds) and the Alarm log.',
    ]),
    GuideSection('trash', 'Deleting songs', <String>[
      'Tap ⋮ → Delete (needs Android 11 or newer) to move a song to Recently deleted in the Playlist tab.',
      'Your phone removes it for good after about 30 days. Open Recently deleted to Restore a song or Delete forever.',
    ]),
    GuideSection('share', 'Ringtones and sharing', <String>[
      'Tap ⋮ → Set as ringtone (VIP) to use a song as your phone ringtone, notification sound or alarm sound. The first time, Android asks you to allow Soundlight to change system settings.',
      'Settings → Library → Change ringtone does the same after you pick a song.',
      'Share sends the music file to another app. Search on YouTube opens a YouTube search for the song.',
    ]),
    GuideSection('backup', 'Backup and new phone', <String>[
      'Settings → Backup & new phone → Back up to a file saves your playlists, favourites, clips, lyrics you typed and settings in one file. Keep it in Google Drive.',
      'On a new phone: copy your music over first, install Soundlight, then choose Restore from a backup file.',
      'A backup does not include your music files, edited song names, artists and covers, or your profile picture.',
    ]),
    GuideSection('vip', 'Free plan and VIP', <String>[
      'Free for everyone: alarms, countdown, stopwatch, music and video playback, lyrics, radio, podcasts and backup.',
      'Free plan limits: 2 songs in the queue, speed up to 2×, clips up to 30 seconds (2 kept), 2 clip songs and 1 merge a day.',
      'VIP removes those limits and adds speed up to 5×, equalizer, fade between songs, ringtones, your own covers and profile picture, finding missing artists, lyric pictures and audio export.',
      'Plans: monthly, yearly or lifetime (one payment). Tap your picture at the top left → Upgrade to VIP. Manage or cancel any time in Google Play → Subscriptions.',
      'VIP follows the Google Play account on your phone. If it does not show up, open Account and tap Restore purchase.',
    ]),
    GuideSection('settings', 'Settings, widget and notification', <String>[
      'Settings has Language, Playback (fade between songs, equalizer, moving bars), Lyrics, Library (rescan, find missing artists, change ringtone), Backup & new phone and About.',
      'Widget: long-press an empty spot on your home screen → Widgets → Soundlight. It shows the song and has buttons for previous, play/pause, next, shuffle, repeat and favourite (shuffle, repeat and favourite work while Soundlight is running).',
      'You can also control playback from the notification and the lock screen.',
    ]),
    GuideSection('help', 'If something goes wrong', <String>[
      'No songs? Allow the Music permission, check that your music files are in the Music or Download folder, then tap Rescan library.',
      '“Can’t play this file”: the file may be damaged or in a format your phone can’t play. Try another song.',
      'No lyrics found? Tap Search and try just the song title, or write them yourself.',
      'Alarm did not ring? Follow the steps in “Alarm, countdown and stopwatch” and use Test alarm.',
      'Anything else: About → Send feedback.',
    ]),
  ],
  'zh_TW': <GuideSection>[
    GuideSection('start', '開始使用', <String>[
      '第一次打開 Soundlight，請允許讀取你的音樂。如果不小心按了「不允許」，到 Android 設定 → 應用程式 → Soundlight → 權限，允許「音樂和音訊」。',
      '你的歌曲會顯示在「歌曲」分頁。找不到歌？在清單上往下拉，或到「設定」→「音樂庫」→「重新掃描」。',
      '下方有「音樂」「影片」「歌單」「鬧鐘」四個按鈕。在「音樂」頁最上面可以切換「歌曲」「電台」「Podcast」。',
      '右上角是搜尋和設定。左上角的頭像可以打開「帳號」（會員、備份、還原購買）。',
    ]),
    GuideSection('music', '播放音樂', <String>[
      '點一首歌就會開始播放。你點的那份清單會變成播放佇列，接著會依序播下一首。',
      '「播放全部」從清單最上面開始播；「隨機播放」會亂數播放。',
      '清單右上角的排序按鈕（顯示「名稱」）可以改成依「名稱」「演出者」或「最近新增」排序。',
      '點歌曲右邊的 ⋮ 有更多功能：「播放佇列」「加入播放清單」「只播放其中一段」「加入我的最愛」「分享」「在 YouTube 搜尋」「設為鈴聲」「編輯歌曲資訊」「歌曲資訊」「刪除」。',
      '想一次選很多首：點清單上方的多選圖示，或長按一首歌。下方的按鈕可以「下一首」「待播」「清單」「最愛」「合併」或「刪除」。',
    ]),
    GuideSection('player', '播放畫面', <String>[
      '點下方的小播放器會打開完整的播放畫面，點左上角的箭頭就能關掉。',
      '中間的大按鈕是播放／暫停、上一首、下一首。左下角是「隨機播放」，右下角的「重複」每按一下會依序切換：不重複、重複整份清單、重複這首歌。',
      '拖曳進度條可以跳到歌曲的其他地方，點愛心就把歌加入「我的最愛」。',
      '歌名旁邊有「送給朋友」（分享音樂檔）和「在 YouTube 搜尋」。',
      '最下面那一排：「封面」／「歌詞」（切換圖片和歌詞）、「播放設定」（速度、睡眠定時、淡入淡出、等化器）、「選片段」、「佇列」、「播放下一首」、「清單」。',
    ]),
    GuideSection('queue', '播放佇列與播放下一首', <String>[
      '「播放下一首」會把歌排在正在播的這首後面。連續對好幾首按，它們會照你按的順序播。',
      '打開「佇列」（在播放畫面，或點歌曲 ⋮ →「播放佇列」）就能看到接下來要播什麼。可以拖曳換順序、點「移除」拿掉一首，或按「清空」。',
      '免費版：佇列最多 2 首。VIP：不限。',
    ]),
    GuideSection('lists', '歌單與我的最愛', <String>[
      '「歌單」頁有「我的最愛」「最近播放」「最常播放」「最近新增」「片段」「最近刪除」，還有你自己建立的歌單。',
      '在任何一首歌點愛心，就會加進「我的最愛」。',
      '「建立新播放清單」可以新增歌單。加歌的方法：歌曲 ⋮ →「加入播放清單」，或打開歌單點「加入歌曲」。',
      '刪除歌單不會刪掉裡面的歌。',
    ]),
    GuideSection('lyrics', '歌詞', <String>[
      '打開播放畫面，點「歌詞」。Soundlight 會用歌名、演出者和長度自動上網找歌詞（可以在「設定」→「歌詞」關掉）。有時間標記的歌詞會跟著音樂走。',
      '歌詞下面有：「搜尋」（換另一份歌詞）、「編輯」或「輸入」（自己打字或貼上）、「歌詞樣式」（大小、顏色）、「歌詞圖片分享」（VIP）、「移除」。',
      '一行的開頭如果有時間，例如 [01:23.45]，這一行就會跟著音樂走。',
      '你自己輸入的歌詞會存在手機裡，也會包含在備份中。',
    ]),
    GuideSection('section', '只播一段與片段', <String>[
      '在播放畫面點「選片段」，可以只聽歌曲的某一段。拖曳滑桿，或點時間直接輸入「開始」和「結束」，再選「重複播放這一段」或「只播一次」。',
      '「把這一段存成片段」會存到「歌單」→「片段」。免費版：片段最長 30 秒，保留 2 個（存新的會取代最舊的）。VIP：不限長度、不限數量。',
      '「剪成新歌」會在背景把這一段做成一首真正的新歌，出現在「Clip & Merge」歌單和 Music/My Clip&Merge 資料夾，「歌曲」清單裡不會顯示。免費版：同時最多 2 首剪出來的歌。',
      '存好的片段也可以在「片段」清單裡「另存成新歌曲」。把片段匯出成音檔分享是 VIP 功能。',
    ]),
    GuideSection('merge', '合併歌曲、剪影片', <String>[
      '長按一首歌開始多選，勾選兩首以上，按「合併」並幫新歌取名。歌曲會照清單的順序接在一起，原本的歌不會變，新歌存在 Music/My Clip&Merge。',
      '合併在背景進行，你可以繼續用 App，做好時會有通知。',
      '免費版：每天合併 1 次。VIP：不限。',
      '影片：選兩部以上「格式相同」的影片，按「合併」。想只留影片的一段，打開影片點「剪影片」（VIP）。',
    ]),
    GuideSection('edit', '編輯歌曲資訊', <String>[
      '點 ⋮ →「編輯歌曲資訊」，可以改歌名、演出者和封面圖片（自己的封面是 VIP 功能）。',
      '這只會改變歌在 Soundlight 裡的樣子，手機裡的音樂檔不會被改。欄位留空就會還原成原本的。',
      '「自動分開「歌手 - 歌名」」可以修好像「Polo G - Partin Ways」這種標題。「根據歌名猜歌手」（VIP）會上網查歌手。',
      '播放畫面的歌詞下面也有同樣兩個工具（「拆分歌名」和「猜歌手」）。想一次處理很多首，用「設定」→「音樂庫」→「找出缺少的歌手」（VIP）。',
    ]),
    GuideSection('media', '影片、照片與錄音', <String>[
      '下方的「影片」有三個分頁：「影片」「照片」「錄音」。',
      '點一部影片就會播放。影片播放時可以調速度、旋轉畫面、重複播放。',
      '長按影片可以多選，再合併或刪除。',
      '「錄影」和「拍照」會打開相機。影片存在 Movies/Soundlight Clips（有些手機會存在相機 App 自己的資料夾），照片存在 Pictures/Soundlight。',
      '「錄音」分頁：點「開始錄音」就能錄自己的聲音。錄音只留在 Soundlight 裡，不會出現在歌曲清單。',
      '如果只看到一部分影片，請到 Android 設定允許存取「所有影片」。',
    ]),
    GuideSection('online', '電台與 Podcast', <String>[
      '在「音樂」頁切到「電台」，可以用名稱或風格搜尋電台，也能從「熱門電台」挑。點「儲存電台」就會放進「我的電台」。',
      '切到「Podcast」，搜尋節目，或貼上它的 RSS 連結。點「追蹤」，再點一集就能播放，App 會記住你聽到哪裡。',
      '電台和 Podcast 都是即時串流，不會下載；沒有連 Wi-Fi 時會用行動數據。',
    ]),
    GuideSection('alarm', '鬧鐘、倒數與碼錶', <String>[
      '下方的「鬧鐘」有三個分頁：「鬧鐘」「倒數」「碼錶」。鬧鐘對所有人都是免費的。',
      '點「新增鬧鐘」，設定時間、重複方式（「只響一次」「每天」「平日」「週末」或自己選星期）、聲音（「早晨音樂」、你自己的音樂、已存的片段，或「手機鬧鈴聲」）和鬧鐘畫面背景。「從小聲慢慢變大聲」會讓音量慢慢加大，也可以設定「貪睡時間」。',
      '想讓鬧鐘一定會響：允許通知、允許精確鬧鐘，並把 Soundlight 的電池用量設成「不受限制」。如果有問題，鬧鐘頁會出現「鬧鐘檢查」卡片和「前往設定」按鈕。',
      '倒數：點一個時間就開始，時間到會響，手機鎖屏也一樣。碼錶：「開始」「暫停」「繼續」「結束」。',
      '長按「鬧鐘」標題可以打開「測試鬧鐘」（10 秒後響）和「鬧鐘紀錄」。',
    ]),
    GuideSection('trash', '刪除歌曲', <String>[
      '點 ⋮ →「刪除」（需要 Android 11 以上）會把歌移到「歌單」頁的「最近刪除」。',
      '大約 30 天後手機會永久清掉。打開「最近刪除」可以「還原」或「永久刪除」。',
    ]),
    GuideSection('share', '鈴聲與分享', <String>[
      '點 ⋮ →「設為鈴聲」（VIP）可以把歌設成來電鈴聲、通知聲或鬧鐘聲。第一次使用時，Android 會請你允許 Soundlight 修改系統設定。',
      '「設定」→「音樂庫」→「更換鈴聲」：先選一首歌，也能做同樣的事。',
      '「分享」會把音樂檔傳給其他 App。「在 YouTube 搜尋」會用歌名開啟 YouTube 搜尋。',
    ]),
    GuideSection('backup', '備份與換新手機', <String>[
      '「設定」→「備份與換新手機」→「備份到檔案」，會把播放清單、我的最愛、片段、你輸入的歌詞和設定存成一個檔案。建議放在 Google 雲端硬碟。',
      '換新手機：先把音樂複製過去，安裝 Soundlight，再選「從備份檔還原」。',
      '備份不包含：音樂檔本身、你改過的歌名／演出者／封面，以及你的頭像。',
    ]),
    GuideSection('vip', '免費版與 VIP', <String>[
      '所有人都免費：鬧鐘、倒數、碼錶、音樂和影片播放、歌詞、電台、Podcast、備份。',
      '免費版的限制：佇列 2 首、速度最高 2 倍、片段最長 30 秒（保留 2 個）、剪出來的歌 2 首、每天合併 1 次。',
      'VIP 沒有這些限制，還有：速度最高 5 倍、等化器、歌曲淡入淡出、設鈴聲、自己的封面和頭像、找出缺少的歌手、歌詞圖片、匯出音檔。',
      '方案：月訂閱、年訂閱或永久（一次付費）。點左上角頭像 →「升級 VIP」。隨時可以到 Google Play 的「訂閱」管理或取消。',
      'VIP 跟著手機上的 Google Play 帳號。如果沒有顯示，打開「帳號」點「還原購買」。',
    ]),
    GuideSection('settings', '設定、小工具與通知', <String>[
      '「設定」裡有「語言」、「播放」（歌曲淡入淡出、等化器、跳動音柱）、「歌詞」、「音樂庫」（重新掃描、找出缺少的歌手、更換鈴聲）、「備份與換新手機」和「關於」。',
      '桌面小工具：長按主畫面空白處 → 小工具 → Soundlight。它會顯示正在播的歌，並有上一首、播放／暫停、下一首、隨機、重複、我的最愛按鈕（隨機、重複、我的最愛要在 Soundlight 還在執行時才有效）。',
      '也可以從通知列和鎖定畫面控制播放。',
    ]),
    GuideSection('help', '遇到問題時', <String>[
      '找不到歌？確認已允許音樂權限、音樂檔放在 Music 或 Download 資料夾，再點「重新掃描」。',
      '出現「無法播放這個檔案」：檔案可能損壞，或是手機不支援這種格式。換一首試試。',
      '找不到歌詞？點「搜尋」，只輸入歌名試試，或自己輸入。',
      '鬧鐘沒響？照「鬧鐘、倒數與碼錶」裡的步驟檢查，並用「測試鬧鐘」試試。',
      '其他問題：「關於」→「意見回饋」。',
    ]),
  ],
  'zh_CN': <GuideSection>[
    GuideSection('start', '开始使用', <String>[
      '第一次打开 Soundlight，请允许读取你的音乐。如果不小心点了“不允许”，到 Android 设置 → 应用 → Soundlight → 权限，允许“音乐和音频”。',
      '你的歌曲会显示在“歌曲”分页。找不到歌？在列表上往下拉，或到“设置”→“媒体库”→“重新扫描”。',
      '下方有“音乐”“视频”“歌单”“闹钟”四个按钮。在“音乐”页最上面可以切换“歌曲”“电台”“播客”。',
      '右上角是搜索和设置。左上角的头像可以打开“账号”（会员、备份、恢复购买）。',
    ]),
    GuideSection('music', '播放音乐', <String>[
      '点一首歌就会开始播放。你点的那份列表会变成播放队列，接着会依次播下一首。',
      '“播放全部”从列表最上面开始播；“随机播放”会随机播放。',
      '列表右上角的排序按钮（显示“名称”）可以改成按“名称”“艺人”或“最近添加”排序。',
      '点歌曲右边的 ⋮ 有更多功能：“播放队列”“添加到播放列表”“只播放其中一段”“加入我的收藏”“分享”“在 YouTube 搜索”“设为铃声”“编辑歌曲信息”“歌曲信息”“删除”。',
      '想一次选很多首：点列表上方的多选图标，或长按一首歌。下方的按钮可以“下一首”“待播”“列表”“收藏”“合并”或“删除”。',
    ]),
    GuideSection('player', '播放画面', <String>[
      '点下方的小播放器会打开完整的播放画面，点左上角的箭头就能关掉。',
      '中间的大按钮是播放／暂停、上一首、下一首。左下角是“随机播放”，右下角的“重复”每点一下会依次切换：不重复、重复整份清单、重复这首歌。',
      '拖动进度条可以跳到歌曲的其他地方，点爱心就把歌加入“我的收藏”。',
      '歌名旁边有“送给朋友”（分享音乐文件）和“在 YouTube 搜索”。',
      '最下面那一排：“封面”／“歌词”（切换图片和歌词）、“播放设置”（速度、睡眠定时、淡入淡出、均衡器）、“选片段”、“队列”、“下一首播放”、“列表”。',
    ]),
    GuideSection('queue', '播放队列与下一首播放', <String>[
      '“下一首播放”会把歌排在正在播的这首后面。连续对好几首点，它们会按你点的顺序播。',
      '打开“队列”（在播放画面，或点歌曲 ⋮ →“播放队列”）就能看到接下来要播什么。可以拖动换顺序、点“移除”拿掉一首，或点“清空”。',
      '免费版：队列最多 2 首。VIP：不限。',
    ]),
    GuideSection('lists', '歌单与我的收藏', <String>[
      '“歌单”页有“我的收藏”“最近播放”“最常播放”“最近添加”“片段”“最近删除”，还有你自己创建的歌单。',
      '在任何一首歌点爱心，就会加进“我的收藏”。',
      '“新建播放列表”可以新增歌单。加歌的方法：歌曲 ⋮ →“添加到播放列表”，或打开歌单点“添加歌曲”。',
      '删除歌单不会删掉里面的歌。',
    ]),
    GuideSection('lyrics', '歌词', <String>[
      '打开播放画面，点“歌词”。Soundlight 会用歌名、艺人和时长自动上网找歌词（可以在“设置”→“歌词”关掉）。带时间标记的歌词会跟着音乐走。',
      '歌词下面有：“搜索”（换另一份歌词）、“编辑”或“输入”（自己打字或粘贴）、“歌词样式”（大小、颜色）、“歌词图片分享”（VIP）、“移除”。',
      '一行的开头如果有时间，例如 [01:23.45]，这一行就会跟着音乐走。',
      '你自己输入的歌词会保存在手机里，也会包含在备份中。',
    ]),
    GuideSection('section', '只播一段与片段', <String>[
      '在播放画面点“选片段”，可以只听歌曲的某一段。拖动滑块，或点时间直接输入“开始”和“结束”，再选“重复播放这一段”或“只播一次”。',
      '“把这一段保存为片段”会存到“歌单”→“片段”。免费版：片段最长 30 秒，保留 2 个（存新的会取代最旧的）。VIP：不限长度、不限数量。',
      '“剪成新歌”会在后台把这一段做成一首真正的新歌，出现在“Clip & Merge”歌单和 Music/My Clip&Merge 文件夹，“歌曲”列表里不会显示。免费版：同时最多 2 首剪出来的歌。',
      '保存好的片段也可以在“片段”列表里“另存为新歌曲”。把片段导出成音频分享是 VIP 功能。',
    ]),
    GuideSection('merge', '合并歌曲、剪视频', <String>[
      '长按一首歌开始多选，勾选两首以上，点“合并”并给新歌取名。歌曲会按列表的顺序接在一起，原来的歌不会变，新歌保存在 Music/My Clip&Merge。',
      '合并在后台进行，你可以继续用应用，做好时会有通知。',
      '免费版：每天合并 1 次。VIP：不限。',
      '视频：选两个以上“格式相同”的视频，点“合并”。想只留视频的一段，打开视频点“剪视频”（VIP）。',
    ]),
    GuideSection('edit', '编辑歌曲信息', <String>[
      '点 ⋮ →“编辑歌曲信息”，可以改歌名、艺人和封面图片（自己的封面是 VIP 功能）。',
      '这只会改变歌在 Soundlight 里的样子，手机里的音乐文件不会被改。栏位留空就会还原成原来的。',
      '“自动分开「歌手 - 歌名」”可以修好像“Polo G - Partin Ways”这种标题。“根据歌名猜歌手”（VIP）会上网查歌手。',
      '播放画面的歌词下面也有同样两个工具（“拆分歌名”和“猜歌手”）。想一次处理很多首，用“设置”→“媒体库”→“找出缺少的歌手”（VIP）。',
    ]),
    GuideSection('media', '视频、照片与录音', <String>[
      '下方的“视频”有三个分页：“视频”“照片”“录音”。',
      '点一个视频就会播放。视频播放时可以调速度、旋转画面、重复播放。',
      '长按视频可以多选，再合并或删除。',
      '“录像”和“拍照”会打开相机。视频保存在 Movies/Soundlight Clips（有些手机会存在相机应用自己的文件夹），照片保存在 Pictures/Soundlight。',
      '“录音”分页：点“开始录音”就能录自己的声音。录音只保留在 Soundlight 里，不会出现在歌曲列表。',
      '如果只看到一部分视频，请到 Android 设置允许访问“所有视频”。',
    ]),
    GuideSection('online', '电台与播客', <String>[
      '在“音乐”页切到“电台”，可以用名称或风格搜索电台，也能从“热门电台”挑。点“收藏电台”就会放进“我的电台”。',
      '切到“播客”，搜索节目，或粘贴它的 RSS 链接。点“关注”，再点一集就能播放，应用会记住你听到哪里。',
      '电台和播客都是实时流媒体，不会下载；没有连 Wi-Fi 时会用移动数据。',
    ]),
    GuideSection('alarm', '闹钟、倒计时与秒表', <String>[
      '下方的“闹钟”有三个分页：“闹钟”“倒计时”“秒表”。闹钟对所有人都是免费的。',
      '点“新增闹钟”，设置时间、重复方式（“只响一次”“每天”“工作日”“周末”或自己选星期）、声音（“早晨音乐”、你自己的音乐、已保存的片段，或“手机闹铃声”）和闹钟画面背景。“从小声慢慢变大声”会让音量慢慢加大，也可以设置“贪睡时间”。',
      '想让闹钟一定会响：允许通知、允许精确闹钟，并把 Soundlight 的电池用量设成“不受限制”。如果有问题，闹钟页会出现“闹钟检查”卡片和“前往设置”按钮。',
      '倒计时：点一个时间就开始，时间到会响，手机锁屏也一样。秒表：“开始”“暂停”“继续”“结束”。',
      '长按“闹钟”标题可以打开“测试闹钟”（10 秒后响）和“闹钟记录”。',
    ]),
    GuideSection('trash', '删除歌曲', <String>[
      '点 ⋮ →“删除”（需要 Android 11 以上）会把歌移到“歌单”页的“最近删除”。',
      '大约 30 天后手机会永久清掉。打开“最近删除”可以“恢复”或“永久删除”。',
    ]),
    GuideSection('share', '铃声与分享', <String>[
      '点 ⋮ →“设为铃声”（VIP）可以把歌设成来电铃声、通知声或闹钟声。第一次使用时，Android 会请你允许 Soundlight 修改系统设置。',
      '“设置”→“媒体库”→“更换铃声”：先选一首歌，也能做同样的事。',
      '“分享”会把音乐文件发给其他应用。“在 YouTube 搜索”会用歌名打开 YouTube 搜索。',
    ]),
    GuideSection('backup', '备份与换新手机', <String>[
      '“设置”→“备份与换新手机”→“备份到文件”，会把播放列表、我的收藏、片段、你输入的歌词和设置保存成一个文件。建议放在 Google 云端硬盘。',
      '换新手机：先把音乐复制过去，安装 Soundlight，再选“从备份文件恢复”。',
      '备份不包含：音乐文件本身、你改过的歌名／艺人／封面，以及你的头像。',
    ]),
    GuideSection('vip', '免费版与 VIP', <String>[
      '所有人都免费：闹钟、倒计时、秒表、音乐和视频播放、歌词、电台、播客、备份。',
      '免费版的限制：队列 2 首、速度最高 2 倍、片段最长 30 秒（保留 2 个）、剪出来的歌 2 首、每天合并 1 次。',
      'VIP 没有这些限制，还有：速度最高 5 倍、均衡器、歌曲淡入淡出、设铃声、自己的封面和头像、找出缺少的歌手、歌词图片、导出音频。',
      '方案：月订阅、年订阅或永久（一次付费）。点左上角头像 →“升级 VIP”。随时可以到 Google Play 的“订阅”管理或取消。',
      'VIP 跟着手机上的 Google Play 账号。如果没有显示，打开“账号”点“恢复购买”。',
    ]),
    GuideSection('settings', '设置、小组件与通知', <String>[
      '“设置”里有“语言”、“播放”（歌曲淡入淡出、均衡器、跳动音柱）、“歌词”、“媒体库”（重新扫描、找出缺少的歌手、更换铃声）、“备份与换新手机”和“关于”。',
      '桌面小组件：长按主屏幕空白处 → 小组件 → Soundlight。它会显示正在播的歌，并有上一首、播放／暂停、下一首、随机、重复、我的收藏按钮（随机、重复、我的收藏要在 Soundlight 还在运行时才有效）。',
      '也可以从通知栏和锁屏界面控制播放。',
    ]),
    GuideSection('help', '遇到问题时', <String>[
      '找不到歌？确认已允许音乐权限、音乐文件放在 Music 或 Download 文件夹，再点“重新扫描”。',
      '出现“无法播放这个文件”：文件可能损坏，或是手机不支持这种格式。换一首试试。',
      '找不到歌词？点“搜索”，只输入歌名试试，或自己输入。',
      '闹钟没响？按“闹钟、倒计时与秒表”里的步骤检查，并用“测试闹钟”试试。',
      '其他问题：“关于”→“意见反馈”。',
    ]),
  ],
};

/// 這個語言有沒有自己的說明書（沒有的話會顯示英文）。
bool guideHas(String code) => kGuide.containsKey(code);

List<GuideSection> guideFor(String code) => kGuide[code] ?? kGuide['en']!;
