> ZIP থেকে শুরু করলে [START-HERE.txt](START-HERE.txt) খুলুন। নিচের Download লিংক সর্বশেষ প্রকাশিত GitHub রিলিজের জন্য।

<h1 align="center">Grabbit Download Manager</h1>
<p align="center">
  <strong>macOS-এ ফাইল, ভিডিও ও টরেন্ট ডাউনলোডের জন্য একটি অ্যাপ</strong><br>
  <sub>v0.9.4　·　macOS 14+　·　Apple Silicon ও Intel　·　SwiftUI + AppKit</sub>
</p>
<p align="center">
  <b>বাংলা</b>　·　<a href="README.en.md">English</a>　·　<a href="#setup">সেটআপ</a>　·　<a href="#features">ফিচার</a>　·　<a href="#browser">এক্সটেনশন</a>　·　<a href="#help">সমস্যার সমাধান</a>
</p>

## [⬇ Download Grabbit for Mac][dmg]

**macOS 14 বা পরের সংস্করণ** · একই DMG-তে Apple Silicon ও Intel · [সব রিলিজ দেখুন][releases]

**Grabbit.dmg** ডাউনলোড করে ইনস্টল করুন। ব্রাউজার এক্সটেনশন ছাড়াও লিংক পেস্ট করে ফাইল নামাতে পারবেন।

**iPhone 0.3 (পরীক্ষামূলক)** · [ইনস্টল করার ধাপ](iPhone/START-HERE.txt) · [Photos, MP3 ও Shortcuts](iPhone/README.md) · iOS 17+ ও Xcode প্রয়োজন। Mac-এর DMG দিয়ে iPhone অ্যাপ ইনস্টল করা যায় না।

<a id="setup"></a>
## ইনস্টল ও প্রথম ডাউনলোড

1. উপরের **Download Grabbit for Mac** চাপুন। [Releases][releases] পেজে গেলে সর্বশেষ রিলিজের **Assets → Grabbit.dmg** বাছুন। **Source code (zip)** ডেভেলপারদের জন্য।
2. DMG খুলে **Grabbit.app** টেনে **Applications** ফোল্ডারে রাখুন।
3. কপি শেষ হলে Finder থেকে Grabbit ডিস্কটি **Eject** করুন। **Applications → Grabbit** খুলুন।
4. **⌘N** চাপুন। সরাসরি ফাইল লিংক পেস্ট করে ফাইলের নাম ও গন্তব্য দেখে **Download** চাপুন। **Complete** হলে ফাইলটি খুলতে ডাবল ক্লিক করুন।

> [!NOTE]
> Apple-এর সাইনিং ও নোটারাইজেশন সম্পর্কে রিলিজের নোট দেখুন। macOS অ্যাপটি যাচাই করতে না পারলে নিরাপত্তা সেটিংস বন্ধ করবেন না।

<a id="features"></a>
## কী কী করতে পারবেন

| ফিচার | ব্যবহার |
| --- | --- |
| সরাসরি ফাইল ডাউনলোড | HTTP ও HTTPS লিংক, সমর্থিত সার্ভারে একাধিক সংযোগ, Stop ও Resume, SHA-256 যাচাই |
| ভিডিও | সমর্থিত পেজে শুধু MP4 রেজোলিউশন। আলাদা অডিও ও ভিডিও থাকলে একসঙ্গে সেভ হয়। |
| টরেন্ট | `.torrent` ও ম্যাগনেট লিংক, ফাইল বাছাই, Seeds, Peers, ETA, আপলোড ও ডাউনলোডের গতি |
| তালিকা ও সার্চ | একই **All Downloads** তালিকায় ফাইল, ভিডিও, টরেন্ট। নাম দিয়ে খুঁজুন বা ফিল্টার বাছুন। |
| কিউ ও সময়সূচি | Priority, Standard, Scheduled ও Low priority কিউ। Scheduled কিউ চলার সময় অ্যাপ খোলা ও Mac জাগ্রত রাখুন |
| স্টোরেজ ও নেটওয়ার্ক | Disk Space, ইতিহাসভিত্তিক Disk Cleaner ও Speed Test। ফাইল Trash-এ পাঠানোর আগে অনুমতি চাওয়া হয় |
| macOS সুবিধা | Quick Look, Finder, মেনু বার, Dock-এ অগ্রগতি ও নোটিফিকেশন |

### ভিডিও ডাউনলোড

**Audio** মেনুতে সাইটের দেওয়া ভাষা দেখুন। **Original** থাকলে সেটি আগে বাছা হয়। প্রতিটি ভিডিওর জন্য অডিও আবার বাছাই হয়। আলাদা অডিও ও ভিডিও ট্র্যাক থাকলে একই সময়ে নামবে। শেষে **Merging** এবং **Verifying** শেষ হতে দিন।

iPhone-এ সরাসরি MP3 সেভ করা যায় এবং নিজের ভিডিও থেকে MP3 তৈরি করা যায়। ওয়েবপেজ লিংক থেকে সরাসরি রূপান্তর সমর্থিত নয়। [বাংলা নির্দেশনা](iPhone/README.md) দেখুন।

**⌘N** চেপে ভিডিও লিংক দিন। MP4 রেজোলিউশন বেছে **Download** চাপুন। **≈** মার্জের আগের সোর্সের সাইজ। সাইট সাইজ না দিলে **Unknown** দেখাবে। স্ট্যাটাসে কত MB এসেছে দেখা যাবে। শেষে **Get Info → Saved bytes** দেখুন। সামঞ্জস্যপূর্ণ স্ট্রিম না থাকলে MP4 তৈরি হবে না।

### টরেন্ট শুরু করার ধাপ

1. **Add torrent** বা **⌘2** চাপুন। **Open .torrent** দিয়ে ফাইল বাছুন অথবা ম্যাগনেট লিংক পেস্ট করুন।
2. গন্তব্য দেখে **Add and choose files** চাপুন। ম্যাগনেট থেকে তালিকা আনতে সক্রিয় পিয়ার লাগতে পারে।
3. **Content** ট্যাবে প্রয়োজনীয় ফাইল টিক দিয়ে **Start** চাপুন। পরে তালিকা বদলাতে আগে **Pause** করুন।
4. **Speed limits** থেকে সীমা ঠিক করে **Apply** চাপুন। মান `0` হলে সীমা থাকে না। **Remove** তালিকা থেকে কাজটি সরায়। ডাউনলোড করা ফাইল ডিস্কে থেকে যায়।

টরেন্ট চলার সময় অন্য পিয়ার আপনার IP দেখতে এবং ফাইলের অংশ পেতে পারে। ডাউনলোড শেষে সিডিং ডিফল্টভাবে বন্ধ থাকে। শুধু অনুমোদিত ফাইল ডাউনলোড ও শেয়ার করুন।

<a id="browser"></a>
## ব্রাউজার এক্সটেনশন

ZIP থেকে বাটন ফেরাতে **Setup-Extension.command** চালান। [বাংলা সেটআপ গাইড](START-HERE.txt) দেখুন।

**Grabbit Link Sender 0.9.4** ঐচ্ছিক। আগের ভার্সন থাকলে পুরোনো এন্ট্রি সরিয়ে নতুন Chromium ফোল্ডার লোড করুন। ভিডিওতে শুধু Grabbit-এর লোগো দেখা যাবে।

1. Grabbit-এ **Tools → Browsers → Prepare Chrome extension** চাপুন। Finder-এ Chromium ফোল্ডারটি দেখা যাবে।
2. Chrome-এর ঠিকানা বারে `chrome://extensions` লিখে Enter চাপুন।
3. **Developer mode** চালু করে **Load unpacked** চাপুন।
4. Finder-এ দেখানো পুরো **Chromium** ফোল্ডারটি বাছুন। ফোল্ডারটি সরাবেন না।
5. খোলা ভিডিও ট্যাব Reload করুন। সমর্থিত YouTube, Facebook ও Vimeo পেজে **Download** বাটন ২ সেকেন্ড পর ফিকে হয়। মাউস রাখলে আবার স্পষ্ট হয়।

**Ardia**-তেও একই Chromium ফোল্ডার ব্যবহার করুন। অ্যাপ না খুললে **Copy link** দিয়ে Grabbit-এর **Add URL**-এ পেস্ট করুন। অন্য ব্রাউজারের জন্য [বিস্তারিত গাইড](Project/Browsers/README.md) দেখুন।

<a id="help"></a>
## সাধারণ সমস্যা

| যা দেখছেন | কী করবেন |
| --- | --- |
| ডাউনলোড লিংকে 404 দেখাচ্ছে | [Releases][releases] খুলে প্রকাশিত DMG আছে কি না দেখুন। প্রথম রিলিজ শেষ না হলে লিংক কাজ করবে না |
| Mac অ্যাপটি যাচাই করতে পারছে না | রিলিজের সাইনিং সংক্রান্ত তথ্য দেখুন। বিশ্বস্ত, নোটারাইজ করা বিল্ড ব্যবহার করুন |
| ওয়েব বা লগইন পেজ দেখাচ্ছে | সরাসরি ফাইল লিংক দিন বা সমর্থিত পাবলিক ভিডিওতে **Try Video** ব্যবহার করুন। লগইন-নির্ভর, প্রাইভেট ও DRM ভিডিও সমর্থিত নয় |
| Resume দিলে শুরু থেকে নামছে | সরাসরি ফাইলে সার্ভারের Resume সমর্থন দরকার। ভিডিও Stop করলে পরের বার শুরু থেকে নামবে |
| টরেন্টের ফাইল তালিকা আসছে না | পিয়ার ও সংযোগ পরীক্ষা করুন। আগের কাজ চালাতে মূল `.torrent` ফাইলটি একই জায়গায় রাখুন |
| এক্সটেনশন দেখা যাচ্ছে না | সঠিক প্রোফাইলে এক্সটেনশন চালু আছে কি না দেখুন। ভিডিও ট্যাব Reload করে টুলবার পপআপ পরীক্ষা করুন |

## প্রয়োজনীয় শর্টকাট

| কী | কাজ | কী | কাজ |
| --- | --- | --- | --- |
| ⌘N | লিংক যোগ | ⌘F | খোঁজা |
| ⌘1 | সব ডাউনলোড | ⌘2 | টরেন্ট |
| ⌘⇧O | টরেন্ট ফাইল খোলা | ⌘⇧M | ম্যাগনেট যোগ |
| ⌘R | আবার চালু | ⌘⇧P | Stop বা Pause |

## Credits

| Contributor | Role |
| --- | --- |
| [Sawhardo Biswas Sikto](https://github.com/sawhardoSikto) | Developer |
| [Shanto Deb Nath](https://github.com/shanto-nath) | UI/UX Designer |

## ডেভেলপারদের জন্য

- [সোর্স থেকে চালানো ও DMG তৈরি](BUILD.md) · [iPhone ও Shortcuts](iPhone/README.md)
- [GitHub-এ পুশ করার ধাপ](GITHUB.md) · [বিল্ড ও নির্ভরতা](Project/README.md) · [ডাউনলোড ইঞ্জিন](Project/ENGINE.md) · [রিলিজ](Project/RELEASE.md)
- Mac ও iPhone-এর নেটিভ বিল্ড এবং ইনস্টলেশন পরীক্ষা করতে Xcode-সহ Mac প্রয়োজন।
- [থার্ড-পার্টি লাইসেন্স](Project/Mac/Notices) প্রকাশের আগে দেখে নিন। সাইনিং কী, টোকেন ও ব্যক্তিগত ডাউনলোডের তথ্য রিপোজিটরিতে রাখবেন না।

[dmg]: https://github.com/sawhardoSikto/Grabbit/releases/latest/download/Grabbit.dmg
[releases]: https://github.com/sawhardoSikto/Grabbit/releases
