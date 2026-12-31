# Grabbit for iPhone · 0.3.0

iOS 17+ এর জন্য SwiftUI অ্যাপ, Share Extension আর দুটি Shortcuts অ্যাকশন। প্রথমবার [বাংলা সেটআপ গাইড](START-HERE.txt) অনুসরণ করো। এই প্যাকেজে সোর্স আছে। App Store বা TestFlight বিল্ড প্রকাশ করা হয়নি।

## কীভাবে ব্যবহার করবে

| কাজ | ধাপ | ফলাফল |
| --- | --- | --- |
| নিজের ভিডিও থেকে MP3 | **Convert a file to MP3 → Photos** অথবা **Files** | Files → On My iPhone → Grabbit |
| সরাসরি MP3 বা MP4 লিংক থেকে অডিও | **MP3 audio** বেছে HTTPS ফাইল লিংক দিয়ে ↓ চাপো | একই ফোল্ডারে MP3 |
| PDF, ZIP বা অন্য সরাসরি ফাইল | **Any file** বেছে HTTPS লিংক দিয়ে ↓ চাপো | একই ফোল্ডারে ডাউনলোড |
| অ্যাপের তালিকা থেকে রূপান্তর | ফাইল চেপে রাখো → **Convert to MP3** | আসল ফাইল অক্ষত থাকে |
| Photos থেকে শেয়ার | একটি ভিডিও → **Share → More → Download with Grabbit → Save MP3 to Files** | তুমি যে ফোল্ডার বেছে নেবে |
| সরাসরি MP4 লিংক থেকে Photos | লিংক শেয়ার করো → **Download with Grabbit → Save video to Photos** | অনুমতি দিলে Photos |

**All Downloads**-এ ফাইল খুঁজতে, খুলতে ও শেয়ার করতে পারবে। অন্য ফোল্ডারে এক্সপোর্ট করলে সেটি এই তালিকায় দেখাবে না। একই নামে ফাইল থাকলে নতুন কপির নামে নম্বর যোগ হবে। ডাউনলোডের সময় MB এবং সার্ভার মোট সাইজ জানালে শতাংশ দেখাবে। অডিও তৈরির সময় আলাদা করে Encoding MP3 দেখাবে।

## Shortcuts থেকে চালাও

1. ইনস্টল করার পর Grabbit একবার খোলো। iPhone-এর **Shortcuts** অ্যাপে নতুন শর্টকাট বানাতে **+** চাপো।
2. অ্যাকশন সার্চে **Grabbit** লিখে **Save MP3 with Grabbit** বেছে নাও। সাধারণ ফাইলের জন্য **Download with Grabbit** নাও।
3. শর্টকাটের **Details → Show in Share Sheet** চালু করো। উপরের Receive অংশে শুধু **URLs** বেছে নাও।
4. অ্যাকশনের **Media URL** বা **Link** ফিল্ড চেপে ধরে **Select Variable → Shortcut Input** দাও। নাম দাও **Grabbit MP3**। Done চাপো।
5. Safari-তে সরাসরি মিডিয়া ফাইলের লিংক চেপে ধরে **Share → Grabbit MP3** চালাও। একবারে একটি URL দাও। অ্যাকশনটি অ্যাপ খুলে কাজ শুরু করে। ফাইল পেতে **Saved** লেখা পর্যন্ত অপেক্ষা করো।

শুধু Photos থেকে ভিডিও শেয়ার করলে আলাদা Shortcut বানাতে হবে না। Share মেনুর অ্যাপ আইকনের সারিতে **More → Edit** থেকে Download with Grabbit প্রিয় তালিকায় যোগ করতে পারো।

## ইনস্টল ও আপডেটের সমস্যা

- **Xcode খোলেনি** — পুরো Xcode ও iOS SDK ইনস্টল করো। চাইলে সরাসরি **Grabbit.xcodeproj** খোলো। নীল প্রজেক্টে **PROJECT → Grabbit → Build Settings → All** থেকে **GRABBIT_ID** খুঁজে নিজের অনন্য আইডি দাও, যেমন `com.myname.grabbitphone1234`। দুটি টার্গেটই এটি ব্যবহার করে। এক্সটেনশনে .Share স্বয়ংক্রিয়ভাবে যোগ হয়।
- **আগে ইনস্টল করা আছে** — আগের প্রজেক্টের GRABBIT_ID ও Team লিখে রাখো। নতুন প্রজেক্টে একই মান দাও। START-iPhone.command প্রথমবার ডিফল্ট আইডি বদলে দেয়। পুরোনো আইডি রাখতে চাইলে সরাসরি প্রজেক্ট খোলো। নতুন কপি ইনস্টল করার আগে প্রয়োজনীয় ফাইল অন্য ফোল্ডারে কপি রাখো।
- **Signing error** — নিজের Apple Account যোগ করা আছে কি না দেখো। দুই টার্গেটেই একই Team ও automatic signing রাখো। ফোনের OS সাপোর্ট করে এমন Xcode ব্যবহার করো।
- **Extension দেখা যাচ্ছে না** — মূল Grabbit স্কিম চালাও। অ্যাপটি একবার খুলে Photos থেকে একটি ভিডিও শেয়ার করো। অ্যাপের সারির More দেখো। সমস্যা থাকলে মূল অ্যাপ থেকে Photos বা Files বেছে নাও।
- **বড় ভিডিওতে Share বন্ধ হয়ে যাচ্ছে** — সরাসরি Grabbit খুলে Convert a file to MP3 ব্যবহার করো। প্রয়োজনীয় খালি জায়গা রাখো। একবারে একটি কাজ চলে। অ্যাপ বা শেয়ার প্যানেল সামনে রাখো।
- **শুধু ওয়েবপেজ এসেছে** — HTML, লগইন পেজ, YouTube/Facebook পেজ, HLS/DASH প্লেলিস্ট, DRM এবং টরেন্ট এই সংস্করণে সমর্থিত নয়। নিজের বা অনুমতিপ্রাপ্ত স্থানীয় ফাইল অথবা সরাসরি HTTPS ফাইল ব্যবহার করো।

## ফাইল ও গোপনীয়তা

ফোনে AVFoundation প্রথম অডিও ট্র্যাক ডিকোড করে। LAME দিয়ে 44.1 kHz স্টেরিও, 192 kbps MP3 তৈরি হয়। আগে থেকেই বৈধ MP3 হলে আবার এনকোড করা হয় না। একাধিক ভাষা থাকলে প্রথম ট্র্যাক ব্যবহার করা হয়। MP4, MOV এবং M4A-এর মতো স্থানীয় ফাইলের কোডেক iOS-এ সমর্থিত হতে হবে। ভিডিওতে অডিও না থাকলে MP3 তৈরি হবে না।

কনভার্ট করার জন্য মিডিয়া কোনো বাইরের সার্ভারে আপলোড করা হয় না। সরাসরি লিংকের জন্য সংশ্লিষ্ট সার্ভারে অনুরোধ যায়। Photos-এ ভিডিও যোগ করতে Add Only অনুমতি চাওয়া হয়। iCloud-এ রাখা ফাইল বেছে নিলে সেটি আগে ডিভাইসে আসতে পারে।

## যাচাই

Mac-এ **Verify.command** চালালে বর্তমান সোর্স দিয়ে ফাইল যাচাই, MP3 এনকোডিং, AVFoundation-এ ছোট ক্লিপ রূপান্তর ও সাইনিং ছাড়া সিমুলেটর বিল্ডের চেষ্টা হবে। সিমুলেটর বিল্ডে Share এক্সটেনশন আছে কি না সেটাও দেখবে। এটি ফোনে ইনস্টল করে না। হাতে পরীক্ষা করার তালিকা [TESTS.txt](TESTS.txt)-এ আছে। নমুনা ভিডিওতে ইচ্ছাকৃতভাবে নীরব অডিও আছে।

## ক্রেডিট

| Contributor | Role |
| --- | --- |
| [Sawhardo Biswas Sikto](https://github.com/sawhardoSikto) | Developer |
| [Shanto Deb Nath](https://github.com/shanto-nath) | UI/UX Designer |

MP3 encoding uses [LAME 3.100](https://lame.sourceforge.io/) by the LAME project. See [source and build notes](Vendor/LAME/NOTICE.md), [LICENSE](Vendor/LAME/LICENSE) and [COPYING](Vendor/LAME/COPYING).

[Apple Developer account](https://developer.apple.com/help/account/basics/about-your-developer-account/) · [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/) · [Apple Shortcuts](https://support.apple.com/guide/shortcuts/apd163eb9f95/ios)
