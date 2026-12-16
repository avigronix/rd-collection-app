/// App ka saara likha hua text (Hinglish) ek jagah — badalna/translate karna ho to sirf yahan.
class S {
  S._();

  // common
  static const retry = 'Dobara try karein';
  static const ok = 'Theek hai';
  static const cancel = 'Nahi';
  static const logout = 'Logout';
  static const loading = 'Ruko...';
  static const noInternet = 'Net nahi hai — internet chalu karke dobara try karein';
  static const serverDown = 'Server se jud nahi paye. Thodi der baad try karein';
  static const sessionExpired = 'Dobara login karein';
  static const somethingWrong = 'Kuch galat ho gaya. Dobara try karein';
  static const badData = 'Bhari hui jaankari galat hai';

  // login
  static const loginTitle = 'Login';
  static const loginSubtitle = 'Apna mobile number daalein';
  static const mobile = 'Mobile number';
  static const mobileOptional = 'Mobile number (baad me bhi daal sakte hain)';
  static const mobileHint = '10 digit';
  static const password = 'Password';
  static const pin = 'PIN (4 digit)';
  static const loginAsCustomer = 'Main customer hoon (PIN se login)';
  static const loginAsStaff = 'Admin / Collector (password se login)';
  static const loginButton = 'Login karein';
  static const mobileWrong = '10 digit ka mobile number daalein';

  // change password
  static const changePasswordTitle = 'Naya password banayein';
  static const changePasswordInfo = 'Admin ne password reset kiya hai. Aage badhne ke liye naya password rakhein.';
  static const oldPassword = 'Purana password';
  static const newPassword = 'Naya password (kam se kam 6 akshar)';
  static const newPasswordAgain = 'Naya password dobara';
  static const passwordsNotSame = 'Dono naye password ek jaise nahi hain';
  static const passwordShort = 'Password kam se kam 6 akshar ka ho';
  static const save = 'Save karein';

  // PIN
  static const pinSetTitle = 'App PIN banayein';
  static const pinSetInfo = 'Har baar app kholne par ye 4 digit PIN puchha jayega';
  static const pinConfirmTitle = 'PIN dobara daalein';
  static const pinUnlockTitle = 'PIN daalein';
  static const pinVerifyTitle = 'Apna PIN daalein';
  static const pinVerifyInfo = 'Naye phone par pehle se bana PIN daalein';
  static const pinNotSame = 'Dono PIN alag hain — phir se banayein';
  static const pinWrong = 'PIN galat hai';
  static const changePin = 'PIN badlo';
  static const oldPin = 'Purana PIN';
  static const newPin = 'Naya PIN';
  static const pinRule = 'PIN sirf 4 number ka hota hai';
  static const pinChanged = 'PIN badal gaya — agli baar naya PIN daalein';
  static String pinLeft(int n) => 'PIN galat hai — $n baar aur';
  static String pinLocked(int minutes) => 'Bahut baar galat PIN. $minutes minute baad try karein';
  static const forgotPin = 'PIN bhool gaye? Dobara login karein';

  // home placeholders
  static String hello(String name) => 'Namaste, $name';
  static const roleAdmin = 'Admin';
  static const roleCollector = 'Collector';
  static const roleCustomer = 'Customer';
  static const comingSoon = 'Ye screen agle milestone me banegi';
  static const syncPendingLogout = 'Phone me entries sync baaki hain. Pehle net chalu karke sync karein, phir logout.';
  static const logoutConfirm = 'Logout karein? Phone se aapka data hat jayega.';

  // tabs (admin)
  static const tabHome = 'Home';
  static const tabCustomer = 'Customer';
  static const tabOnline = 'Online';
  static const tabMessage = 'Message';
  static const tabReport = 'Report';

  // common states
  static const netNeeded = 'Iske liye net chahiye';
  static const loadMore = 'Aur dikhao';
  static const edit = 'Badlein';
  static const share = 'Share karein';
  static const back = 'Wapas';
  static const optional = '(zaroori nahi)';
  static const notFound = 'Nahi mila';
  static String lastSync(String time) => 'Aakhri sync: $time';
  static const syncing = 'Sync ho raha hai...';
  static const neverSynced = 'Abhi sync nahi hua — neeche kheench kar sync karein';

  // sync badge + sheet (A4)
  static String syncPending(int n) => '$n entry sync baaki';
  static String allSynced(String time) => 'Sab sync · $time';
  static const allSyncedNow = 'Sab sync ho gaya';
  static const syncTitle = 'Sync';
  static const syncNow = 'Abhi sync karo';
  static const syncInfo = 'Bina net ke bhi entry karein — entry phone me surakshit rehti hai, gayab nahi hoti. '
      'Net aate hi apne-aap server par chali jaati hai (app khulne par, har 15 min, net wapas aane par). '
      'Ek entry kabhi do baar nahi judti.';
  static const syncFailedTitle = 'Server ne ye entries nahi li';
  static const syncFailedHelp = 'Ye phone me hi rahengi aur har sync me dobara jayengi. Admin ko batayein.';
  static String syncFailedCount(int n) => '$n entry me galti';

  // customers list
  static const customers = 'Customer';
  static const newCustomer = 'Naya';
  static const searchCustomer = 'Naam ya mobile se dhoondhein';
  static const noCustomers = 'Abhi koi customer nahi';
  static const noSearchResult = 'Is naam/mobile se koi customer nahi';
  static String rdCount(int n) => '$n RD account';
  static String baaki(String amount) => '$amount baaki';
  static String collectorChip(String name) => 'Collector: $name';

  // customer detail
  static const rdAccounts = 'RD account';
  static const newRd = 'Naya RD';
  static const noAccounts = 'Abhi koi RD account nahi';
  static const rdPassbook = 'RD passbook';
  static const sbAccount = 'SB account';
  static const payers = 'Online bhejne wale';
  static String payersCount(int n) => '$n jude';
  static const statementLink = 'Statement link';
  static String shareLinkText(String name, String url) => '$name ji, aapka RD khata yahan dekhein: $url';
  static const aadhaar = 'Aadhaar';
  static String aadhaarMasked(String last4) => 'XXXX XXXX $last4';
  static const notes = 'Note';
  static const loginOn = 'Customer login chalu';

  // customer form
  static const newCustomerTitle = 'Naya customer';
  static const editCustomerTitle = 'Customer badlein';
  static const name = 'Naam';
  static const dob = 'Janm tithi (DOB)';
  static String dobYearOnly(String year) => 'Aadhaar par sirf saal mila ($year) — janm tithi khud chunein';
  static const address = 'Pata';
  static const aadhaarLast4 = 'Aadhaar ke aakhri 4 digit';
  static const aadhaarScan = 'Aadhaar scan';
  static const aadhaarScanInfo = 'Photo save nahi hoti. Sirf naam, janm tithi aur aakhri 4 digit bharte hain.';
  static const aadhaarScanWebOnly = 'Scan sirf phone par chalta hai';
  static const aadhaarScanFailed = 'Saaf photo lein — kuch padha nahi gaya';
  static const aadhaarScanPartial = 'Kuch cheez nahi mili — saaf photo lein ya khud bharein';
  static const aadhaarScanDone = 'Scan se bhara gaya — ek baar check kar lein';
  static const collector = 'Collector';
  static const noCollector = 'Koi nahi (admin khud)';
  static const messageChannel = 'Message kaise bhejein';
  static const whatsapp = 'WhatsApp';
  static const sms = 'SMS';
  static const passbookWith = 'RD passbook kiske paas';
  static const sbStatus = 'SB account';
  static const sbNo = 'SB account no.';
  static const sbPassbookWith = 'SB passbook kiske paas';
  static const ownerPaas = 'Owner ke paas';
  static const customerPaas = 'Customer ke paas';
  static const hai = 'Hai';
  static const nahi = 'Nahi';
  static const nameShort = 'Naam kam se kam 2 akshar ka ho';
  static const aadhaarWrong = 'Aadhaar ke aakhri 4 digit hi daalein';
  static const customerSaved = 'Customer save ho gaya';

  // account
  static const perMonth = '/mahina';
  static String roz(String amount) => 'Roz $amount';
  static String maturity(String date) => 'Maturity $date';
  static String jamaOf(String jama, String yog) => 'Jama $jama / $yog';
  static const jama = 'Jama';
  static const yog = 'Total';
  static const shesh = 'Baaki';
  static const monthPoora = 'Mahina poora';
  static const poora = 'Poora';
  static const adhoora = 'Adhoora';
  static const chhoota = 'Chhoota';
  static const aage = 'Aage';
  static String advance(String amount) => '$amount aage';
  static String kisht(String done) => '$done kisht';
  static String kulJama(String amount) => 'Kul jama $amount';
  static String kulJamaWithOld(String amount, int old) => 'Kul jama $amount (app se pehle ki $old kisht milakar)';
  static const monthPrepaid = 'Is mahine ki kisht pehle se jama';
  static const oldInstallmentsShort = 'App se pehle jama kisht';
  static const entryFromLabel = 'App me entry kab se';
  static const poNoMissing = 'PO no. baaki';
  static const statusLate = 'Late (default)';
  static const statusDiscontinued = 'Band';
  static const statusMatured = 'Maturity';
  static const statusClosed = 'Closed';
  static const allPaid = 'Saari kisht poori';
  static const calendarOffline = 'Calendar ke liye net chahiye';
  static String oldData(String time) => 'Purana data ($time) — net aane par naya';
  static const entries = 'Entries';
  static const noEntries = 'Abhi koi entry nahi';
  static const edited = 'Edited';
  static const cash = 'Cash';
  static const online = 'Online';
  static String dayInfo(String weekday, String date, String due, String paid, String milaOn, {String? online}) =>
      '$weekday $date · due $due · aaya $paid${milaOn.isEmpty ? '' : ' · paisa mila $milaOn'}'
      '${online == null ? '' : ' · online $online statement baaki'}';
  static const qr = 'QR card';

  // account form
  static const newAccountTitle = 'Naya RD account';
  static const editAccountTitle = 'RD account badlein';
  static const monthly = 'Mahine ka amount (₹)';
  static const daily = 'Roz ka amount (₹)';
  static const openingDate = 'Khulne ki tareekh';
  static const maturityDate = 'Maturity tareekh';
  static const maturityAuto = 'Khulne ki date chunte hi 5 saal baad apne aap (badal sakte hain)';
  static const poAccountNo = 'PO account no. (12 digit)';
  static const aslaasNo = 'ASLAAS no.';
  static const holderName = 'Khata-dharak ka naam';
  static const paidByLabel = 'Paisa kisne diya';
  static const paidBy = 'Diya';
  static String paidByShort(String n) => 'Diya: $n';
  static const holderHelp = 'Post Office me khata kisi aur ke naam ho (biwi, bhai...) tab likhein';
  static const postOfficeName = 'Post office ka naam';
  static const oldAccountSwitch = 'Post Office me pehle se kisht jama hai? (purana khata)';
  static const oldAccountSwitchInfo = 'Naya khata hai to ise band hi rehne dein';
  static const oldInstallments = 'Post Office me kitni kisht jama hai';
  static const openingJama = 'Is mahine ab tak kitna jama (₹)';
  static const openingJamaInfo = 'Chal rahe mahine me app se pehle jo paisa mila — utne din apne aap bhar jayenge';
  static const oldInstallmentsInfo = 'Ye mahine jama maane jayenge, inki entry app me nahi hogi';
  static String entryStartsFrom(String date) => 'App me entry $date se shuru hogi';
  static const oldMissing = 'Kitni kisht jama hui likhein (1 ya zyada)';
  static const status = 'Status';
  static const statusActive = 'Chalu (active)';
  static const statusDiscontinuedLong = 'Band (discontinued)';
  static const statusMaturedLong = 'Maturity (matured)';
  static const statusClosedLong = 'Closed — saari list se hat jayega';
  static const reason = 'Wajah (amount/tareekh badli ho to zaroori)';
  static const amountWrong = 'Sahi amount daalein (jaise 100 ya 100.50)';
  static const dailyMoreThanMonthly = 'Roz ka amount mahine ke amount se zyada nahi ho sakta';
  static const monthNotFull = 'Is hisaab se mahina poora nahi hoga';
  static const poNoWrong = 'PO account no. 12 digit ka ho (ya khaali)';
  static const oldWrong = 'Kisht 1 se 59 tak likhein';
  static const pickDate = 'Tareekh chunein';
  static const accountSaved = 'RD account save ho gaya';
  static const accountClosedGone = 'Khata closed — ab list me nahi dikhega';

  // QR card
  static const qrTitle = 'QR card';
  static const qrScanText = 'Scan karke paisa bhejein';
  static const qrNote = 'Message mita na dein — isi se aapka paisa aapke khate me judega';
  static String qrCode(String code, String roz) => 'Code: $code  ·  Roz $roz';
  static const qrNeedNet = 'QR pehli baar banane ke liye net chahiye';
  static String qrShareText(String name, String code) => '$name ji, RD ka paisa is QR se bhejein. Code: $code';

  // entry (A3)
  static const newEntry = 'Nayi Entry';
  static const addEntry = 'Entry';
  static const accountEntry = 'Is account me entry';
  static const pickAccount = 'Kis RD account me?';
  static const amount = 'AMOUNT';
  static const collectorLabel = 'COLLECTOR';
  static const khud = 'Khud';
  static const receivedOn = 'Paisa kab mila';
  static String todayDate(String d) => 'Aaj, $d';
  static const customerQr = 'Customer ka QR (sab khaton ka)';
  static const qrNoMobile = 'Mobile nahi — QR nahi bana. Mobile daalein';
  static const qrAfterSync = 'QR sync ke baad banega';
  static const addMobile = 'Mobile daalein';
  static const mobileNone = 'Mobile nahi';
  static const mobileInvalid = 'Mobile number 10 digit ka hona chahiye';
  static const mobileSaved = 'Mobile save ho gaya — QR ban gaya';
  static const mobileQueued = 'Mobile phone me save — net aane par server par jayega';
  static const newAccountsMonth = 'Is mahine naye khate';
  static String openedOn(String d) => 'Khula $d';
  static String openedBy(String n) => 'Kholne wala: $n';
  static const openedByHead = 'Kisne khola';
  static const onlineAaj = 'ONLINE / STATEMENT';
  static const statementJudaToday = 'Statement se juda (aaj)';
  static const pehchaanBaakiAmt = 'Pehchaan baaki';
  static const statementBaakiLabel = 'Statement baaki (collector ne bataya)';
  static String nClaims(int n) => '$n claim';
  static const collectorsToday = 'COLLECTOR — AAJ';
  static String layaMila(String laya, String mila) => 'Laya $laya · Mila $mila';
  static String farakAmt(String f) => 'Farak $f';
  static String haathMe(String a) => 'Haath me $a';
  static const cashMila = 'Cash mil gaya';
  static String cashMilaTitle(String name) => '$name se cash mila';
  static const cashMilaHelp = 'Jitna paisa haath me mila utna likhein (kam mila to farak laal dikhega)';
  static const cashMilaDone = 'Cash mil gaya — save';
  static const poSplit = '₹20,000 split (Agent Portal)';
  static const poSplitShort = '20k split';
  static const poSplitHelp = 'Sab khate chune hain — jinka paisa is baar nahi dena unka tick hatayein. '
      'Purane (late) khate me mahine badal sakte hain. Har group ka muldhan ₹20,000 tak; default fee upar ja sakti hai.';
  static String splitChosen(int n, String total) => '$n khate · muldhan $total';
  static const splitDo = 'Split karo';
  static String splitFrom(String m) => '$m se';
  static const splitMonths = 'Mahine';
  static String splitGroupTitle(int n) => 'Group $n';
  static String splitGroupSummary(String muldhan, String fee, String total) => 'Muldhan $muldhan + fee $fee = $total';
  static const splitRef = 'Ref no. daalein (jama ho gaya)';
  static const splitRefSaved = 'Group jama ho gaya — ref save';
  static String splitRefDone(String ref) => 'Jama ✓ Ref $ref';
  static const excel = 'Excel';
  static const syncFirstVisit = 'Naya customer pehle sync hone dein (net aane par)';
  static const savedOnPhone = 'Phone me save — net aane par server par jayega';
  static const needNetForEdit = 'Badalne ke liye net chahiye';
  static String khateCount(int n) => n == 1 ? '1 khata' : '$n khate';
  static const collectorTodayOnly = 'Collector ki entry hamesha aaj ki hoti hai';
  static const ruleHelp = 'Paisa apne aap lagega: pehle sabse purane baaki din (sab khaton me, purana khata pehle), '
      'phir aaj, phir aage ke din.';
  static const calendarLive = 'CALENDAR (is entry ke baad)';
  static const newDays = 'Bindu (•) wale din is entry se bhare';
  static const partialTitle = 'ADHOORE DIN';
  static String partialRow(String due, String paid, String baaki) => 'Jama karna $due · Hua $paid · Baaki $baaki';
  static const bandReason = 'Customer ke saare khate band hain — entry ki wajah likhein';
  static const bandNoEntry = 'Customer ke saare khate band hain — entry nahi ho sakti';
  static const noAccountsEntry = 'Is customer ka koi khata nahi — pehle khata kholein';
  static String extraWarn(String amount) => '$amount saari kisht se zyada hai — save hoga, admin ko alert jayega';
  static const statementBaakiHelp = 'Online diya bataya — bank statement me aane par jama hoga';
  static String statementBaaki(String amount) => 'Statement baaki $amount';
  /// "Online diya" ka asar (andaza): after = online jodne ke baad baaki (null = sab jama).
  static String statementBaakiAfter(String amount, String? after) =>
      'Online $amount statement baaki · ${after == null ? 'uske baad sab jama' : 'uske baad $after baaki'}';
  static const onlineAndaza = 'Online (statement baaki)';
  static String onlineCalendarNote(String amount) =>
      'Neele din: $amount online bataya hai — bank statement aane par pakka jama hoga';
  static const noteLabel = 'Note (zaroori nahi)';
  static String saveAndSend(String channel) => 'Save + ${channel == 'sms' ? 'SMS' : 'WhatsApp'} bhejo';
  static const saveOnly = 'Sirf save karo';
  static const enterAmount = 'Amount daalein';
  static const reasonNeeded = 'Wajah likhein (kam se kam 3 akshar)';
  static String rozKul(String total, String parts) => 'Roz kul $total = $parts';
  static String startsOn(String label, String date) => '$label: $date se shuru';
  static const splitTitle = 'KIS KHATE ME KITNA';
  static String paidTill(String date) => 'Ab $date tak bhara';
  static String entryTotal(String amount) => 'Kul entry $amount';
  static const previewGuess = 'Andaza (net nahi) — sync ke baad pakka';

  // raseed
  static const receiptTitle = 'Raseed';
  static String receiptNo(String no) => 'Raseed no. $no';
  static const savedOnServer = 'Server par save';
  static const syncBaaki = 'Sync baaki';
  static const savedOffline = 'Phone me save — net aate hi sync hogi';
  static const liya = 'Liya';
  static const din = 'Din';
  static const hisaab = 'Hisaab';
  static const baakiAfter = 'Aaj tak baaki';
  static String reopen(String channel) => '${channel == 'sms' ? 'SMS' : 'WhatsApp'} dobara kholo';
  static const messagePending = 'Message "Message baaki" list me hai — baad me bhej sakte hain';
  static const done = 'Ho gaya';
  static const cantOpen = 'WhatsApp/SMS khul nahi paya';

  // ---------------------------------------------------------------- vasuli wala (A5)
  static const tabAaj = 'Aaj';
  static const tabHisaab = 'Hisaab';
  static const todayTitle = 'Aaj ki vasooli';
  static String todayProgress(int done, int total) => '$total me se $done ghar ho gaye';
  static const noToday = 'Aaj ke liye koi customer nahi';
  static const paid = 'Poora';
  static const band = 'Band';
  static String cashDone(String amount) => 'Cash $amount';
  static String onlineSaid(String amount) => 'Online bataya $amount';
  static const nahiDiya = 'Nahi diya';
  static const visitTitle = 'Is ghar ka nateeja';
  static const visitCash = 'Cash liya — entry';
  static const visitOnline = 'Online (QR) diya';
  static const visitOnlineHelp = 'Ye paisa nahi, sirf bataya hua — bank statement se pakka hoga';
  static const visitNahi = 'Nahi diya';
  static const visitNahiHint = 'Wajah (jaise: ghar band, baad me dega)';
  static const visitSaved = 'Save ho gaya';
  static const openKhata = 'Khata dekho';
  static const onlineAmount = 'Customer ne kitna bheja';

  static const aajLiya = 'Aaj liya';
  static const haathMeCash = 'Haath me cash';
  static const cashAsOf = 'Server ke hisaab se';
  static String plusUnsynced(String amount) => '+ $amount phone me (sync baaki)';
  static const handoverAsk = 'Admin ko cash diya';
  static const handoverAmount = 'Kitna cash diya';
  static const handoverNote = 'Note (zaroori nahi)';
  static const handoverSent = 'Admin ko bhej diya — confirm ka intezaar';
  static const handoverNeedsNet = 'Cash dene ke liye net chahiye';
  static const myHandovers = 'Cash diya (handover)';
  static const myEntries = 'Meri entries';
  static const hStatusPending = 'Confirm baaki';
  static const hStatusConfirmed = 'Confirm';
  static const hStatusRejected = 'Mana';
  static String farak(String amount) => 'Farak $amount';
  static String received(String amount) => 'Mila $amount';

  // admin: handover
  static const handoverTitle = 'Collector · haath me cash';
  static const pendingHandovers = 'Confirm karne hain';
  static const noPendingHandovers = 'Koi handover baaki nahi';
  static const confirm = 'Confirm';
  static const reject = 'Mana karo';
  static const receivedAmount = 'Asal me kitna mila';
  static const rejectReason = 'Kyun mana kar rahe hain';
  static const takeCash = 'Cash liya';
  static String pendingAsk(String amount) => 'Maanga $amount';
  static const allCollectors = 'Sab collector';
  static const todayCashLabel = 'Aaj';

  // ---------------------------------------------------------------- online aaya (A6)
  static const onlineTitle = 'Online aaya';
  static const onlineSub = 'HDFC statement se';
  static const statement = 'Statement';
  static const bankMeAaya = 'Bank me aaya';
  static const juda = 'Jud gaye';
  static const pehchaanBaaki = 'Pata karo';
  static const rdNahi = 'RD ka nahi';
  static String tabCount(String label, int n) => '$label ($n)';
  static const tabBaaki = 'Pata karo';
  static const shayadYe = 'Shayad ye customer';
  static const haanJodo = 'Haan, jodo';
  static const doosra = 'Doosra chuno';
  static const chuno = 'Customer chuno';
  static const unknownHelp = 'App ko pata nahi ye paisa kis customer ka hai. Naam aur UPI ID dekh kar '
      '"Customer chuno" dabayein. RD ka paisa nahi hai (dukaan, ghar ka) to "RD ka nahi".';
  static const payerUpi = 'UPI ID';
  static const payerNote = 'Note';
  static const movedToBaaki = 'Wapas "Pata karo" me aa gaya';
  static const jodneKeBaad = 'Jodne ke baad is bhejne wale ka har payment apne aap judega';
  static const checkKarein = 'Check karein';
  static const wapasLo = 'Wapas lo';
  static const wapasReason = 'Wapas lene ki wajah';
  static const forgetPayer = 'Is bhejne wale ko bhi bhool jao? (aage apne aap nahi judega)';
  static const linkReason = 'Account band hai — jodne ki wajah likhein';
  static String dinBand(String day) => '$day ke saare online payment jud gaye ✓';
  static const noUnknown = 'Sab jud gaye — kuch pata karna baaki nahi';
  static const noMatched = 'Abhi koi payment nahi juda';
  static const noNotRd = 'Koi "RD ka nahi" payment nahi';
  static const uploadTitle = 'Statement daalo';
  static const uploadHelp = 'HDFC ki PDF / Excel / CSV file chunein';
  static const uploading = 'Statement padh rahe hain...';
  static const passwordTitle = 'File ka password';
  static const passwordHelp = 'Ye statement password se band hai';
  static const savePassword = 'Ye password yaad rakho';
  static const uploadDone = 'Statement ho gaya';
  static const pickCustomerTitle = 'Kis customer me jodein?';
  static const searchCustomerAny = 'Naam, mobile, QR code ya PO no.';
  static const allDays = 'Sab din';
  static String utr(String last) => 'UTR ...$last';
  static const noName = 'Naam nahi mila';

  // ---------------------------------------------------------------- message baaki (A7)
  static const messagesTitle = 'Message baaki';
  static String messagesSub(int n) => '$n message · ek tap me bhejo, ya chhod do';
  static const groupSab = 'Sab';
  static const groupJama = 'Jama';
  static const groupReminder = 'Reminder';
  static const groupEdited = 'Edited';
  static const groupPo = 'Post Office';
  static const groupAccount = 'Naya account';
  static String sendOn(String channel) => channel == 'sms' ? 'SMS bhejo' : 'WhatsApp pe bhejo';
  static const chhodo = 'Chhodo';
  static const agleMessage = 'Agle message';
  static const freeNote = 'Message aapke apne number se jata hai · koi charge nahi';
  static const noMessages = 'Koi message baaki nahi';
  static const reminderBanao = 'Reminder banao';
  static const reminderConfirm = 'Jin customer ka aaj tak paisa baaki hai, sabko reminder banega. Banayein?';
  static String channelLabel(String c) => c == 'sms' ? 'SMS' : 'WhatsApp';

  // ---------------------------------------------------------------- customer app (A8)
  static String namaste(String name) => 'Namaste, $name';
  static const myAccounts = 'Mere RD account';
  static const kulJamaLabel = 'Kul jama';
  static const aajTakBaaki = 'Aaj tak baaki';
  static const sabJama = 'Sab jama hai';
  static const madeBy = 'Powered by';
  static const madad = 'Madad';
  static const madadChahiye = 'Madad chahiye?';
  static const callKaro = 'Call karein';
  static const whatsappKaro = 'WhatsApp karein';
  static const shikayat = 'Shikayat karein';
  static const shikayatHint = 'Kya dikkat hai? (jaise: paisa diya par entry nahi dikh rahi)';
  static String shikayatAbout(String amount, String date) => '$date ki $amount wali entry ke baare me shikayat';
  static const complaintSent = 'Shikayat bhej di — admin jawab dega';
  static const myComplaints = 'Meri shikayat';
  static const complaintOpen = 'Jawab baaki';
  static const complaintResolved = 'Jawab mila';
  static String reply(String text) => 'Jawab: $text';
  static const myQr = 'Mera QR';
  static const customerNeedsNet = 'Khata dekhne ke liye net chahiye';

  // ---------------------------------------------------------------- dashboard (A9)
  static const aajKiVasooli = 'Aaj ki vasooli';
  static const isMahine = 'Is mahine';
  static String mahina(String amount) => 'Mahina $amount';
  static const nayiEntry = 'Nayi entry';
  static const onlineAaya = 'Online aaya';
  static const message = 'Message';
  static const postOffice = 'Post Office';
  static const aajKaKaam = 'Aaj ka kaam';
  static const onlineMilanBaaki = 'Online milan baaki';
  static const messageBhejneHain = 'Message bhejne hain';
  static const lateAccounts = 'Late (default) account';
  static const handoverBaaki = 'Cash handover confirm baaki';
  static const shikayatBaaki = 'Shikayat ka jawab baaki';
  static const alertsLabel = 'Alerts (7 din)';
  static const syncBaakiPhones = 'Collector ke phone me sync baaki';
  static const poReadyLabel = 'Post Office jama ke liye ready';
  static const vasuliWaleCash = 'Collector · haath me cash';
  static const sabDekho = 'Sab dekho';
  static String nPayment(int n) => '$n payment';
  static String nAccount(int n) => '$n account';
  static const sabKaamHoGaya = 'Aaj ka sab kaam ho gaya';
  static const settings = 'Settings';
  static const users = 'Collector';
  static const alerts = 'Alerts';
  static const complaints = 'Shikayat';
  static String expectedToday(String amount) => 'Aaj aana tha $amount';

  // post office
  static String poSub(String month) => '$month ki kisht';
  static const poReadyHero = 'Jama karne ke liye ready';
  static String poNoMissingCount(int n) => '$n account me PO no. baaki — list me nahi';
  static const kamAaya = 'Kam aaya';
  static const lateWarn = 'Late (3 mahine)';
  static const closingLabel = 'Band / maturity';
  static const tabReady = 'Ready';
  static const tabKam = 'Kam';
  static const tabLate = 'Late';
  static const tabClosing = '3 saal / maturity';
  static const paidOut = 'Paisa nikal diya';
  static const paidOutReason = 'Post Office se paisa nikal diya';
  static String paidOutConfirm(String name) =>
      '$name ka paisa Post Office se nikal ke de diya? Account Closed ho jayega aur har list se hat jayega '
      '(pura hisaab data me safe rahega).';
  static const tabDone = 'Jama ✓';
  static String months(int n) => '$n mahina';
  static String defaultFee(String amount) => 'default fee $amount';
  static String collectedShort(String got, String short) => 'Aaya $got · kam $short';
  static const agentPortal = 'Agent Portal list (CSV)';
  static const jamaHoGaya = 'Jama ho gaya · Ref no. daalo';
  static const refNo = 'Agent Portal ka Ref / schedule no.';
  static String jamaConfirm(int n, String amount) => '$n account, kul $amount — jama likhein?';
  static const jamaDone = 'Jama likh diya — message "Message baaki" me';
  static const noneSelected = 'Koi account chuna nahi';
  static const undoDeposit = 'Jama wapas lo';
  static const undoReason = 'Wapas lene ki wajah';
  static const poFilter = 'Post office ka naam (khaali = sab)';
  static const makeFeeMsg = 'Default fee message';
  static const makeMaturityMsg = 'Maturity message';
  static const messageMade = 'Message bana — "Message baaki" me';
  static const nothingHere = 'Yahan abhi kuch nahi';
  static String refShort(String ref, String date) => 'Ref $ref · $date';

  // report
  static const reportTitle = 'Report';
  static const kulVasooli = 'Kul vasooli';
  static String cashAmt(String a) => 'Cash $a';
  static String onlineAmt(String a) => 'Online $a';
  static const last7 = '7 din';
  static const last30 = '30 din';
  static const thisMonth = 'Is mahina';
  static const collectorsTitle = 'Collector';
  static String collectorLine(String cash, int percent, int visited, int missed) =>
      'Liya $cash · $percent% · gaye $visited · chhoote $missed';
  static String inHand(String a) => 'Haath me $a';
  static String timeFarak(int n) => '$n time farak';
  static String farEntries(int n) => '$n door se';
  static const baakiWale = 'Baaki wale';
  static const monthlyReport = 'Mahine ka hisaab';
  static const growthReport = 'Badhat (growth)';
  static const auditLog = 'Audit log';
  static const khataReport = 'Khata (RD / SB)';
  static const khataPending = 'Khulna baaki';
  static const khataOpened = 'Khul gaye';
  static String khataMissing(String what) => '$what khulna baaki';
  static const pdf = 'PDF';
  static const pdfShare = 'PDF banao / bhejo';
  // PDF ke column
  static const mobileShort = 'Mobile';
  static const codeShort = 'Code';
  static const lateMonths = 'Late mahine';
  static const baakiHead = 'Baaki';
  static const monthHead = 'Mahina';
  static const expectedHead = 'Aana tha';
  static const newAccountsHead = 'Naye account';
  static const newCustomersHead = 'Naye customer';
  static const runningHead = 'Chalu khate';
  static const targetHead = 'Mahine ka target';
  static const rdPoNo = 'RD PO no.';
  static const khulnaBaaki = 'Khulna baaki';
  static const passbooksHead = 'Passbook kiske paas';
  static const poReadyPdf = 'Post Office Ready list';
  static const aslaasHead = 'ASLAAS';
  static const monthsHead = 'Mahine';
  static const amountHead = 'Amount';
  static const feeHead = 'Default fee';
  static String expectedVs(String got, String exp) => 'Aaya $got / aana tha $exp';
  static String lateStreak(int n) => '$n mahine late';
  static String growthLine(int acc, int cust, int running) => 'Naye account $acc · naye customer $cust · chalu $running';
  static const collectorDay = 'Aaj ka din';
  static String distance(int m) => '$m m door';

  // alerts
  static const noAlerts = 'Koi alert nahi';
  static const alertEntries = 'Entries';
  static const alertClaims = 'Online dava';
  static const noClaimAlerts = 'Sab online dave statement me mil gaye';
  /// Collector ne "Online diya" bataya, statement me poora nahi mila: "₹500 bataya · ₹300 mila · ₹200 nahi mila".
  static String claimGap(String said, String got, String left) => '$said bataya · $got mila · $left nahi mila';

  // QR / payer / khata link
  static const qrRegenerate = 'QR dobara banao';
  static const qrRegenerateWarn =
      'Naya QR code banega. Purana chhapa / bheja hua QR is khate ko NAHI pehchanega (us par aaya paisa Online me "Pata karo" me jayega). Pakka?';
  static const qrRegenerated = 'Naya QR ban gaya — customer ko naya QR bhejein';
  static const payerForget = 'Ye payer hatayein?';
  static const payerForgetHelp = 'Agli baar is payer ka paisa apne aap is customer me nahi judega.';
  static const payerForgotten = 'Payer hata diya';
  static const newShareLink = 'Naya khata link (purana band)';
  static const newShareLinkWarn = 'Naya link banega aur purana link kaam karna band kar dega. Pakka?';

  // vasuli wale (admin)
  static const addCollector = 'Naya collector';
  static const nameLabel = 'Naam';
  static const passwordLabel = 'Password (kam se kam 6)';
  static const collectorHelp = 'Banate hi collector is mobile + password se login kar sakta hai.';
  static const collectorAdded = 'Collector ban gaya — ab login kar sakta hai';
  static const userActive = 'Chalu';
  static const blocked = 'Block';
  static const blockUser = 'Block karo';
  static const unblockUser = 'Chalu karo';
  static String blockPendingWarn(int n) =>
      'Dhyan dein: is phone me $n entry sync baaki hain. Block ke baad ye server par nahi aa payengi — pehle collector se "Abhi sync karo" karwa lein.';
  static String blockConfirm(String name) => '$name ko block karein? Wo turant login nahi kar payega.';
  static String unblockConfirm(String name) => '$name ko chalu karein? Wo phir se login kar payega.';
  static const userBlocked = 'Block ho gaya — ab login nahi kar payega';
  static const userUnblocked = 'Chalu ho gaya';
  static const resetPassword = 'Password badlo';
  static const passwordReset = 'Password badal diya — purane login band';
  static const phoneNeverSynced = 'Phone se abhi tak sync nahi hua';
  static String phonePending(int n) => n == 0 ? 'Sab sync' : 'Phone me $n entry sync baaki';
  static const noUsers = 'Koi collector nahi — "Naya collector" dabayein';
  static const customerPin = 'Customer login PIN';
  static const customerPinHint = '4 digit PIN (customer isi se login karega)';
  static const pinSaved = 'PIN set ho gaya';

  // settings
  static const upiId = 'Owner UPI ID (HDFC current account)';
  static const payeeName = 'Payee naam (QR par)';
  static const statementPassword = 'Statement password';
  static const passwordSaved = 'Password save hai';
  static const passwordNotSaved = 'Password save nahi';
  static const changeLabel = 'Badlo';
  static const notFilled = 'Khaali hai — bharein';
  static const removeLabel = 'Hatao';
  static const sundayChhodo = 'Sunday chhodo';
  static const sundayHelp = 'On: Sunday ki kisht nahi lagegi. Off (abhi): har din kisht, Sunday bhi.';
  static const sundayConfirm = 'Badalne par saare account ka hisaab dobara banega. Theek hai?';
  static const upiIdHelp = 'Aapki apni UPI ID jo HDFC current account me paisa daalti hai (jaise naam@hdfcbank). '
      'Ye har customer ke QR me jaati hai. Khaali ho to QR kaam nahi karega.';
  static const payeeNameHelp = 'Aapka (agent ka) naam — customer ke UPI app me "kisko bhej rahe" me dikhega. '
      'Customer ka naam nahi.';
  static const statementPasswordHelp = 'HDFC statement file kholne ka password (aksar Customer ID). Save ho to har '
      'baar nahi poochhega. Hatao = bhool jao, Badlo = naya likho.';
  static const claimDaysHelp = 'Collector ne "Online diya" likha aur itne din me bank statement me nahi mila to alert.';
  static const graceDaysHelp = 'Mahina khatam hone ke baad itne din me paisa poora ho jaye to account late nahi dikhega.';
  static const timeAlertHelp = 'Collector ke phone ki ghadi galat ho (entry ka time galat) to Alerts me batayega. '
      'Zaroorat nahi to band rakhein.';
  static const claimDays = 'Online dava alert (din)';
  static const graceDays = 'Late se pehle chhoot (din)';
  static const timeAlert = 'Phone ka time alert';
  static const timeMinutes = 'Kitne minute farak par';
  static const templates = 'Message templates';
  static const templateDefault = 'Default';
  static const templateCustom = 'Badla hua';
  static const resetDefault = 'Default wapas';
  static String placeholdersHelp(String list) => 'Ye khaane likh sakte hain: $list';
  static const saved = 'Save ho gaya';

  // complaints (admin)
  static const tabOpen = 'Jawab baaki';
  static const tabResolved = 'Jawab diya';
  static const replyLabel = 'Jawab likhein';
  static const replyBtn = 'Jawab do';
  static const replySend = 'Jawab WhatsApp/SMS se bhejo';
  static const noComplaints = 'Koi shikayat nahi';

  // entry edit / delete (admin; collector sirf apni entry ka amount)
  static const editEntry = 'Entry badlo';
  static const deleteEntry = 'Entry hatao';
  static const editReason = 'Kyun badal rahe hain';
  static const deleteReason = 'Kyun hata rahe hain';
  static const newAmount = 'Naya amount';
  static const entryChanged = 'Entry badal di — "Edited" dikhega';
  static const entryDeleted = 'Entry hata di';
  static const syncFirst = 'Pehle sync hone dein, phir badlein';
  static const collectorEditHelp = 'Sirf amount badal sakte hain, jitni baar chahein — jab tak admin ko is din ka '
      'cash nahi diya. Admin ko pata chalega ki entry badli.';
  // client ki di hui list (14-12-2026); aakhri = khud likhein
  static const editReasons = [
    'Customer ne call kiya',
    'Galat amount likh gaya',
    'Galat khate me entry',
    'Do baar entry ho gayi',
    'Cash/Online galat chuna',
    'Bank statement se mila',
    'Customer ki shikayat',
    'Admin ko cash kam mila',
    editReasonOther,
  ];
  static const editReasonOther = 'Anya (likhein)';
  static const editReasonWrite = 'Wajah likhein';
  static const entryHistory = 'Badlav (history)';
  static const historyEmpty = 'Koi badlav nahi';
  static String editedAt(String when) => 'Edited $when';
  static const historyCreate = 'Entry bani';
  static const historyUpdate = 'Badli';
  static const historyDelete = 'Hatayi';
  static String historyChange(String field, String from, String to) => '$field: $from → $to';
  static const fieldNames = {'amount': 'Amount', 'mode': 'Cash/Online', 'received_on': 'Kab mila', 'collected_by': 'Collector', 'note': 'Note', 'paid_by_name': 'Kisne diya'};
}
