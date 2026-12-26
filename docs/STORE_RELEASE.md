# Store release: Google Play and the App Store

Everything the stores ask for, in the order it is needed. Texts marked "paste"
go into the store consoles as they are.

## 1. Before either store

- [ ] Run the new Supabase migration `20261225000000_rafiq_network_lane.sql`
      (`supabase db push`) and redeploy the `dua-amen` function.
- [ ] Vercel environment variables: `RAFIQ_PROBE_KEY` (any long random text;
      needed only to run `GET /api/rafiq?probe=1` with header `x-rafiq-probe`),
      and optionally `NOTICES_SECRET`. Set `RAFIQ_ORIGINS` to the site address
      instead of `*`.
- [ ] Privacy policy is live at `https://rakatain-website.vercel.app/privacy.html`
      (updated 26 December 2026: all AI providers listed; kids data stays on the
      phone except a typed question about a story, sent with the story text only).
- [ ] Support email: `janahussam3@gmail.com` (also used by "يوجد خطأ هنا؟" when
      the reader has no account).
- [ ] Screenshots from a real phone: home, mushaf, prayer times, Rafiq with a
      sourced answer, a hadith with its explanation, the kids section.
- [ ] The items in `docs/RELEASE_CHECKLIST.md` under "Must happen before anyone
      outside the team installs it" are licences and reviews. The app never
      claims scholarly approval; keep the store texts the same way until an
      approval exists in writing.

## 2. Google Play

1. Play Console > Create app: name `ركعتين`, default language Arabic, App, Free.
2. Repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
   `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. The next push builds
   `rakatain-play-bundle` (the `.aab`) in the Actions run.
3. Upload the `.aab` to Internal testing first, then Production.
4. App content:
   - Ads: No. Advertising ID: No.
   - Target audience: 13 and over is the honest choice for the whole app (it has
     accounts and an AI assistant for adults). The kids section is used with a
     parent; do not opt into the Families programme unless the AI assistant is
     removed for child profiles and the policy is reviewed.
   - Data safety: Collected: name and email (account, optional), app activity
     (prayer log, reading position, habits, for sync, optional), user-generated
     text (questions to Rafiq, sent to the AI provider, not linked to identity).
     Encrypted in transit: Yes. Deletion: in app and by email.
   - Permissions declarations: exact alarms (`SCHEDULE_EXACT_ALARM`) and
     full-screen intent (`USE_FULL_SCREEN_INTENT`): the Fajr alarm and the adhan
     reminder are the app's core alarm feature. Without approval, remove
     full-screen intent and the alarm still rings as a high-priority notice.
5. Store listing: texts in section 4.

## 3. App Store

1. Apple Developer Program (paid yearly). Bundle id `com.rakatain.app`.
2. App Store Connect > New app: name `ركعتين`, primary language Arabic, bundle
   id above, SKU `rakatain`.
3. Codemagic (no Mac needed): connect the repository, add the App Store Connect
   integration "Rakatain ASC" and the group "rakatain" as described at the top of
   `codemagic.yaml`, then start the "iOS release" workflow. The build goes to
   TestFlight by itself.
4. To check that the iPhone app compiles before spending Codemagic minutes: Actions
   tab > CI > Run workflow. The `ios` job builds without signing.
5. App Privacy: same answers as Google's data safety above. Tracking: No.
6. Export compliance: the app stores its data with SQLCipher (standard AES) and
   uses HTTPS. Answer the encryption questions in App Store Connect when asked.
7. Age rating questionnaire: no objectionable content; "Unrestricted web access":
   No (links open the browser outside the app).
8. App Review notes (paste):

   > Rakatain is a Quran and daily worship companion. Rafiq is an AI assistant
   > that answers only with cited verses and hadith and refers rulings to
   > official fatwa centres; it never gives fatwas. In the kids section, Rafiq's
   > general questions have pre-written, reviewed answers, and verses are
   > recited by a human reciter. Under each story a child may type a question
   > about it; the answer is generated from that story's text only, nothing
   > identifying the child is sent, and a parent can turn it off in settings.
   > No account is needed to review the app.

## 4. Listing texts (paste)

**Name:** ركعتين

**Subtitle (App Store, 30):** القرآن وصلاتك ووردك كل يوم

**Short description (Play, 80):** مصحف ومواقيت وأذكار وعادات يومية، وشرح الأحاديث، وقسم آمن للأطفال

**Keywords (App Store, 100):** قرآن,مصحف,أذكار,مواقيت الصلاة,قبلة,حديث,ختمة,تحفيظ,أطفال,أدعية,رمضان,تفسير

**Description:**

ركعتين رفيقك اليومي مع القرآن والصلاة.

- المصحف بالرسم العثماني مطابق لمصحف مجمع الملك فهد، مع التفسير الميسر وتلاوة لأشهر القراء، والسورة كلها أمامك والآية تتلوّن مع الشيخ.
- مواقيت الصلاة والقبلة تُحسب على هاتفك، ومنبه للفجر.
- الأذكار وحصن المسلم، كل ذكر بمصدره.
- الأحاديث بكتابها ورقمها ودرجتها، وزر يفتح الحديث في مصدره، وشرح من موسوعة الأحاديث النبوية يعمل دون إنترنت.
- ختمة وخطة حفظ ومراجعة، وعادات صغيرة تبنيها يومًا بيوم.
- قسم للأطفال: قصص الأنبياء والصحابة بمصادرها وبصوت راوٍ، ورحلة حفظ لآخر ثلاثة أجزاء من القرآن، وألعاب تعليمية متجددة، والآيات والأدعية بصوت شيخ قارئ.
- قصص الصحابة والسيرة للكبار، كل فصل بمصدره وتوضيح لكلماته.
- رفيق: مساعد بالذكاء الاصطناعي يوصلك للمعلومة ومصدرها، وليس مفتيًا، ويحيلك في الفتوى لدار الإفتاء والأزهر.

بلا إعلانات، وبياناتك على هاتفك إلا إذا اخترت الحساب للمزامنة.

**Category:** Books (App Store) / Books & Reference (Play). Secondary: Lifestyle.
