# Grabbit প্রকাশের গাইড

[রিপোজিটরি](https://github.com/sawhardoSikto/Grabbit) · [নতুন রিলিজ](https://github.com/sawhardoSikto/Grabbit/releases/new) · [রিলিজের বর্ণনা](RELEASE-NOTES.md) · [ব্যবহারকারীর গাইড](README.md)

দুটি কাজ আলাদাভাবে করবেন। প্রথমে Git দিয়ে সোর্স কোড ও README পাঠান। তারপর নিজের Mac-এ তৈরি DMG ফাইলটি GitHub Releases-এ আপলোড করুন। README-র লিংক আগে থেকেই বসানো আছে। এই প্যাকেজে স্বয়ংক্রিয় রিলিজ চালু নেই।

## ১. সঠিক ফোল্ডারে যান

ZIP খুলুন। **Grabbit** ফোল্ডারে `README.md`, `GITHUB.md`, `Project` ও `Make-DMG.command` পাশাপাশি আছে কি না দেখুন।

Terminal-এ `cd` লিখে একটি স্পেস দিন। Finder থেকে পুরো **Grabbit** ফোল্ডারটি Terminal-এ টেনে এনে Enter চাপুন। ফোল্ডারটি Downloads-এ থাকলে সরাসরি চালাতে পারেন।

```bash
cd "$HOME/Downloads/Grabbit"
ls -a
```

## ২. প্রথমবার সোর্স পুশ করুন

নতুন ফোল্ডার ও খালি রিপোজিটরির জন্য এই কমান্ডগুলো ব্যবহার করুন।

```bash
git init -b main
git remote add origin https://github.com/sawhardoSikto/Grabbit.git
git add .
git status --short
```

ফাইলের তালিকায় README ও Project থাকবে। DMG, স্থানীয় বিল্ড, ব্যক্তিগত ফাইল বা সাইনিং কী থাকলে আগে সেগুলো বাদ দিন। পুশ করলে সোর্স কোড পাবলিক হবে।

```bash
git commit -m "Add Grabbit 0.9.4 for macOS with setup guides and credits"
git push -u origin main
```

[GitHub রিপোজিটরিতে](https://github.com/sawhardoSikto/Grabbit) গিয়ে README দেখা যাচ্ছে কি না মিলিয়ে নিন। এখনো DMG প্রকাশ না হলে ডাউনলোড লিংকে 404 দেখা স্বাভাবিক।

## ৩. নিজের তৈরি DMG আপলোড করুন

1. DMG খুলে অ্যাপটির সংস্করণ মিলিয়ে নিন। নিচের উদাহরণ 0.9.4-এর জন্য। অন্য সংস্করণ হলে সেই সংস্করণের সঙ্গে ট্যাগ, সোর্স ও রিলিজের বিবরণ মিলিয়ে নিন।
2. নিজের Mac-এ থাকা DMG-এর একটি কপি তৈরি করুন। কপির নাম দিন **Grabbit.dmg**। Finder-এ **Get Info → Name & Extension** দেখে নিশ্চিত হোন নামটি যেন `Grabbit.dmg.dmg` না হয়।
3. [নতুন রিলিজ ফর্ম](https://github.com/sawhardoSikto/Grabbit/releases/new) খুলুন। **Choose a tag** থেকে `v0.9.4` লিখে নতুন ট্যাগ তৈরি করুন। Target হিসেবে `main` রাখুন।
4. Title দিন **Grabbit 0.9.4 for macOS**। [RELEASE-NOTES.md](RELEASE-NOTES.md) থেকে বর্ণনা কপি করুন। নিজের বিল্ডের সাইনিং ও নোটারাইজেশনের অবস্থা মিলিয়ে তারপর বর্ণনা দিন।
5. রিলিজের ফাইল আপলোড অংশে **Grabbit.dmg** টেনে দিন। আপলোড শেষ হওয়া পর্যন্ত অপেক্ষা করুন। **Set as latest release** নির্বাচন করুন। **Pre-release** বন্ধ রাখুন। **Publish release** চাপুন।
6. [Releases](https://github.com/sawhardoSikto/Grabbit/releases)-এর **Assets**-এ DMG আছে কি না দেখুন। এরপর একটি প্রাইভেট ব্রাউজার উইন্ডোতে সরাসরি ডাউনলোড লিংক খুলে পরীক্ষা করুন।

### সবাইকে যে লিংকটি দেবেন

[Download Grabbit for Mac](https://github.com/sawhardoSikto/Grabbit/releases/latest/download/Grabbit.dmg)

```text
https://github.com/sawhardoSikto/Grabbit/releases/latest/download/Grabbit.dmg
```

প্রতিটি নতুন রিলিজে একই `Grabbit.dmg` নাম রাখলে এই লিংক বদলাতে হবে না। DMG ফাইলটি সোর্সে কমিট করার দরকার নেই।

> [!IMPORTANT]
> GitHub-এ প্রকাশ করলেই Apple-এর নোটারাইজেশন হয়ে যায় না। নোটারাইজ করা না থাকলে macOS অ্যাপটি খুলতে বাধা দিতে পারে। [সাইনিং ও নোটারাইজেশন গাইড](Project/RELEASE.md) এবং [থার্ড-পার্টি লাইসেন্স](Project/Mac/Notices) প্রকাশের আগে দেখুন।

## ৪. পরের বার পরিবর্তন পাঠানো

```bash
git add .
git status --short
git commit -m "Update Grabbit documentation"
git push
```

শুধু লেখা বদলালে নতুন DMG লাগবে না। অ্যাপ বদলালে নতুন ভার্সন ও তার সঙ্গে মেলা DMG দিয়ে আরেকটি রিলিজ প্রকাশ করুন।

## সাধারণ সমস্যা

| বার্তা | করণীয় |
| --- | --- |
| `Author identity unknown` | এই রিপোতে `git config user.name "Sawhardo Biswas Sikto"` ও `git config user.email "YOUR_VERIFIED_EMAIL"` সেট করুন। ইমেইলের জায়গায় নিজের GitHub-এ যাচাই করা ঠিকানা বা GitHub-এর noreply ঠিকানা দিন। তারপর আবার commit করুন |
| `Authentication failed` | GitHub CLI ইনস্টল থাকলে `gh auth login --web --git-protocol https` এবং `gh auth setup-git` চালিয়ে আবার push করুন। টোকেন কোডে রাখবেন না |
| `remote origin already exists` | `git remote -v` দিয়ে URL মিলিয়ে নিন। ঠিক থাকলে remote add ধাপটি বাদ দিন |
| `non-fast-forward` | রিমোটের পরিবর্তন আগে দেখে নিন। আগের কাজ মুছে ফেলতে পারে এমন force push ব্যবহার করবেন না |
| ডাউনলোডে 404 | Latest রিলিজটি প্রকাশিত কি না, রিপো পাবলিক কি না এবং ফাইলটির নাম হুবহু `Grabbit.dmg` কি না মিলিয়ে দেখুন |

[GitHub-এর রিলিজ নির্দেশনা](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository) · [সরাসরি ডাউনলোডের নিয়ম](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases)
