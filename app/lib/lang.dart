import 'package:flutter/foundation.dart';

/// অ্যাপের ভাষা — বাংলা / English।
/// Settings থেকে বদলানো যায়, SharedPreferences-এ 'app_language'
/// হিসেবে সেভ থাকে (ডিফল্ট 'bn')। বদলালে ValueNotifier-এর
/// মাধ্যমে MaterialApp-সহ পুরো অ্যাপ সাথে সাথে রি-বিল্ড হয়।
class Lang {
  static final ValueNotifier<String> code = ValueNotifier('bn');

  static bool get isEn => code.value == 'en';

  /// টেমপ্লেটে {name}, {shop}, {amount} ধরনের placeholder থাকে —
  /// কল সাইটে .replaceAll('{name}', ...) করে বসাতে হয়।
  static String t(String key) =>
      _s[key]?[code.value] ?? _s[key]?['bn'] ?? key;

  static const Map<String, Map<String, String>> _s = {
    // ----- অ্যাপের নাম ও সাধারণ -----
    'app_name': {
      'bn': 'হিসাব ঘর',
      'en': 'Hisab Ghor',
    },
    'app_tagline': {
      'bn': 'দোকানের বাকি খাতা — যার যার হিসাব তার তার',
      'en': "Your shop's credit ledger — everyone's account is their own",
    },
    'login': {
      'bn': 'লগইন করুন',
      'en': 'Log in',
    },
    'logout': {
      'bn': 'লগআউট',
      'en': 'Log out',
    },
    'logout_btn': {
      'bn': 'লগআউট করুন',
      'en': 'Log out',
    },
    'cancel': {
      'bn': 'বাতিল',
      'en': 'Cancel',
    },
    'save': {
      'bn': 'সংরক্ষণ করুন',
      'en': 'Save',
    },
    'create': {
      'bn': 'তৈরি করুন',
      'en': 'Create',
    },
    'no': {
      'bn': 'না',
      'en': 'No',
    },
    'yes_delete': {
      'bn': 'হ্যাঁ, মুছুন',
      'en': 'Yes, delete',
    },
    'baki': {
      'bn': 'বাকি',
      'en': 'Due',
    },
    'joma': {
      'bn': 'জমা',
      'en': 'Paid',
    },
    'date': {
      'bn': 'তারিখ',
      'en': 'Date',
    },
    'amount': {
      'bn': 'টাকার পরিমাণ',
      'en': 'Amount',
    },
    'name': {
      'bn': 'নাম',
      'en': 'Name',
    },
    'customer': {
      'bn': 'কাস্টমার',
      'en': 'Customer',
    },
    'shopkeeper': {
      'bn': 'দোকানদার',
      'en': 'Shopkeeper',
    },
    'mobile_number': {
      'bn': 'মোবাইল নম্বর',
      'en': 'Mobile number',
    },
    'pin_4digit': {
      'bn': '৪ সংখ্যার পিন',
      'en': '4-digit PIN',
    },
    // ----- রোল -----
    'role_owner': {
      'bn': 'মালিক',
      'en': 'Owner',
    },
    'role_shopkeeper': {
      'bn': 'দোকানদার',
      'en': 'Shopkeeper',
    },
    'role_customer': {
      'bn': 'কাস্টমার',
      'en': 'Customer',
    },
    // ----- লগইন -----
    'enter_mobile_pin': {
      'bn': 'মোবাইল নম্বর ও ৪ সংখ্যার পিন দিন',
      'en': 'Enter your mobile number and 4-digit PIN',
    },
    'offline_mode': {
      'bn': 'সার্ভার পাওয়া যায়নি — অফলাইন মোডে ঢুকছেন',
      'en': 'Server not reachable — entering offline mode',
    },
    'login_failed': {
      'bn': 'মোবাইল নম্বর বা পিন ভুল, অথবা সার্ভার বন্ধ আছে',
      'en': 'Wrong mobile number or PIN, or the server is down',
    },
    'create_account': {
      'bn': 'নতুন অ্যাকাউন্ট খুলুন',
      'en': 'Create a new account',
    },
    // ----- রেজিস্টার -----
    'open_account': {
      'bn': 'অ্যাকাউন্ট খুলুন',
      'en': 'Create account',
    },
    'your_name': {
      'bn': 'আপনার নাম',
      'en': 'Your name',
    },
    'pin_again': {
      'bn': 'পিন আবার দিন',
      'en': 'Enter PIN again',
    },
    'shop_name': {
      'bn': 'দোকানের নাম',
      'en': 'Shop name',
    },
    'shop_code': {
      'bn': 'দোকান কোড',
      'en': 'Shop code',
    },
    'shop_code_hint': {
      'bn': 'দোকানদারের কাছ থেকে কোডটি নিন',
      'en': 'Ask your shopkeeper for the code',
    },
    'enter_shop_code': {
      'bn': 'দোকান কোড দিন',
      'en': 'Enter the shop code',
    },
    'invalid_shop_code': {
      'bn': 'দোকান কোডটি সঠিক নয় — যেমন HG-4821',
      'en': 'The shop code is not correct — e.g. HG-4821',
    },
    'your_shop_code': {
      'bn': 'আপনার দোকান কোড',
      'en': 'Your shop code',
    },
    'shop_code_copied': {
      'bn': 'কোড কপি হয়েছে',
      'en': 'Code copied',
    },
    // ----- ভেরিফাইড ব্যাজ + সার্টিফিকেট -----
    'verified': {
      'bn': 'ভেরিফাইড',
      'en': 'Verified',
    },
    'verified_shop': {
      'bn': 'ভেরিফাইড দোকান',
      'en': 'Verified shop',
    },
    'verified_in_months': {
      'bn': 'ভেরিফাইড হতে আর {n} মাস',
      'en': '{n} more months to get verified',
    },
    'verified_keep_active': {
      'bn': 'নিয়মিত অ্যাপ ব্যবহার করলেই ভেরিফাইড ব্যাজ পাবেন',
      'en': 'Keep using the app regularly to get the verified badge',
    },
    'certificate_title': {
      'bn': 'ভেরিফাইড সার্টিফিকেট',
      'en': 'Verified Certificate',
    },
    'certificate_heading': {
      'bn': 'হিসাব ঘর ভেরিফাইড দোকান',
      'en': 'Hisab Ghor Verified Shop',
    },
    'certificate_note': {
      'bn': 'এই দোকানটি হিসাব ঘর অ্যাপে যাচাইকৃত দোকান হিসেবে নিবন্ধিত।',
      'en': 'This shop is registered as a verified shop on the Hisab Ghor app.',
    },
    'certificate_verified_on': {
      'bn': 'ভেরিফাইড: {date}',
      'en': 'Verified: {date}',
    },
    'certificate_pdf': {
      'bn': 'সার্টিফিকেট PDF পাঠান',
      'en': 'Share certificate PDF',
    },
    'certificate_proves': {
      'bn': 'এই সার্টিফিকেটটি প্রমাণ করে যে',
      'en': 'This certificate proves that',
    },
    'certificate_body': {
      'bn': 'উক্ত দোকানটি হিসাব ঘর কর্তৃক যাচাইকৃত একটি বিশ্বস্ত দোকান হিসেবে স্বীকৃতি পেয়েছে।',
      'en': 'This shop is recognised as a trusted shop verified by Hisab Ghor.',
    },
    'certificate_no': {
      'bn': 'সার্টিফিকেট নং',
      'en': 'Certificate No.',
    },
    'certificate_owner': {
      'bn': 'দোকানের মালিক',
      'en': 'Shop owner',
    },
    'certificate_verified_date': {
      'bn': 'ভেরিফাইডের তারিখ',
      'en': 'Verified on',
    },
    'shop_status': {
      'bn': 'দোকানদারের অবস্থা',
      'en': 'Shop Status',
    },
    'not_verified': {
      'bn': 'ভেরিফাইড নয়',
      'en': 'Not verified',
    },
    'enter_name': {
      'bn': 'নাম দিন',
      'en': 'Enter your name',
    },
    'enter_valid_mobile': {
      'bn': 'সঠিক ১১ সংখ্যার মোবাইল নম্বর দিন',
      'en': 'Enter a valid 11-digit mobile number',
    },
    'enter_pin': {
      'bn': '৪ সংখ্যার পিন দিন',
      'en': 'Enter a 4-digit PIN',
    },
    'pin_mismatch': {
      'bn': 'দুইবার একই পিন দিন',
      'en': 'Enter the same PIN twice',
    },
    'enter_shop_name': {
      'bn': 'দোকানের নাম দিন',
      'en': 'Enter the shop name',
    },
    // ----- এন্ট্রি ডায়ালগ -----
    'new_entry': {
      'bn': 'নতুন এন্ট্রি — {name}',
      'en': 'New entry — {name}',
    },
    'edit_entry': {
      'bn': 'এন্ট্রি এডিট করুন',
      'en': 'Edit entry',
    },
    'baki_took': {
      'bn': 'বাকি নিলো',
      'en': 'Took on credit',
    },
    'joma_gave': {
      'bn': 'জমা দিলো',
      'en': 'Paid',
    },
    'how_paid': {
      'bn': 'কীভাবে জমা দিলো?',
      'en': 'How was it paid?',
    },
    // কাস্টমারের নিজের প্যানেলে প্রথম পুরুষে ("আমি")।
    'baki_took_me': {
      'bn': 'বাকি নিলাম',
      'en': 'I took on credit',
    },
    'joma_gave_me': {
      'bn': 'জমা দিলাম',
      'en': 'I paid',
    },
    'how_paid_me': {
      'bn': 'কীভাবে জমা দিলাম?',
      'en': 'How did I pay?',
    },
    'pay_cash': {
      'bn': 'ক্যাশ',
      'en': 'Cash',
    },
    'pay_bkash': {
      'bn': 'বিকাশ',
      'en': 'bKash',
    },
    'pay_nagad': {
      'bn': 'নগদ',
      'en': 'Nagad',
    },
    'note_label': {
      'bn': 'কী বাবদ / নোট',
      'en': 'What for / Note',
    },
    'enter_amount': {
      'bn': 'সঠিক টাকার পরিমাণ দিন',
      'en': 'Enter a valid amount',
    },
    'saved_server': {
      'bn': 'সার্ভারে সংরক্ষিত হয়েছে',
      'en': 'Saved to the server',
    },
    'saved_offline': {
      'bn': 'অফলাইনে সংরক্ষিত — অনলাইনে এলে সার্ভারে যাবে',
      'en': 'Saved offline — will sync when online',
    },
    // ----- এন্ট্রি মুছা -----
    'delete_entry_title': {
      'bn': 'এন্ট্রি মুছবেন?',
      'en': 'Delete this entry?',
    },
    // ----- লেজার -----
    'add_entry': {
      'bn': 'বাকি / জমা যোগ করুন',
      'en': 'Add credit / payment',
    },
    'total_baki': {
      'bn': 'মোট বাকি',
      'en': 'Total due',
    },
    'total_joma': {
      'bn': 'মোট জমা',
      'en': 'Total paid',
    },
    'balance_due': {
      'bn': 'বাকি আছে',
      'en': 'Still due',
    },
    // বাকির চেয়ে বেশি জমা হলে সেটা কাস্টমারের অগ্রিম —
    // মাইনাস নয়, প্লাস অঙ্কে অগ্রিম লেবেলে দেখায়।
    'advance_due': {
      'bn': 'অগ্রিম আছে',
      'en': 'Advance',
    },
    'advance': {
      'bn': 'অগ্রিম',
      'en': 'Advance',
    },
    'advance_amount': {
      'bn': 'অগ্রিম {amount}',
      'en': 'Advance {amount}',
    },
    'all_months': {
      'bn': 'সব মাস',
      'en': 'All months',
    },
    'send_pdf': {
      'bn': 'হিসাব PDF পাঠান',
      'en': 'Send ledger PDF',
    },
    'no_entries': {
      'bn': 'কোনো এন্ট্রি নেই',
      'en': 'No entries yet',
    },
    'sync_pending': {
      'bn': 'সিঙ্ক বাকি',
      'en': 'Sync pending',
    },
    // ----- দোকানদার হোম -----
    'new_customer': {
      'bn': 'নতুন কাস্টমার',
      'en': 'New customer',
    },
    'pin_label': {
      'bn': 'পিন (৪ সংখ্যা)',
      'en': 'PIN (4 digits)',
    },
    'customer_created': {
      'bn': 'কাস্টমার তৈরি হয়েছে',
      'en': 'Customer created',
    },
    'customer_create_failed': {
      'bn': 'সার্ভারে তৈরি হয়নি: {error} — অফলাইনে কাস্টমার যোগ করা যায় না, সার্ভার চালু করুন',
      'en':
          "Could not create on the server: {error} — customers can't be added offline; start the server",
    },
    'remind_title': {
      'bn': 'বাকির রিমাইন্ডার',
      'en': 'Due reminder',
    },
    'remind_msg': {
      'bn':
          'আসসালামু আলাইকুম {name}, আপনার {shop} দোকানে {amount} বাকি আছে। অনুগ্রহ করে জমা দিন। — {shop}',
      'en':
          'Assalamu Alaikum {name}, you have {amount} due at {shop}. Please pay it. — {shop}',
    },
    'send_sms': {
      'bn': 'SMS পাঠান',
      'en': 'Send SMS',
    },
    'whatsapp': {
      'bn': 'WhatsApp',
      'en': 'WhatsApp',
    },
    'msg_app_failed': {
      'bn': 'মেসেজ অ্যাপ খোলা যায়নি',
      'en': 'Could not open the messaging app',
    },
    'search_hint': {
      'bn': 'কাস্টমারের নাম বা নম্বর খুঁজুন',
      'en': 'Search by customer name or number',
    },
    'add_from_contacts': {
      'bn': 'কন্টাক্ট থেকে যোগ করুন',
      'en': 'Add from contacts',
    },
    'contact_pick_failed': {
      'bn': 'কন্টাক্ট বাছাই করা যায়নি — হাতে লিখে দিন',
      'en': 'Could not pick a contact — please type it in',
    },
    'entry_search_title': {
      'bn': 'এন্ট্রি খুঁজুন',
      'en': 'Search entries',
    },
    'entry_search_hint': {
      'bn': 'অঙ্ক, নোট বা তারিখ দিয়ে এন্ট্রি খুঁজুন',
      'en': 'Search entries by amount, note or date',
    },
    'entry_search_all_hint': {
      'bn': 'নাম, নম্বর, অঙ্ক বা নোট দিয়ে সব এন্ট্রি খুঁজুন',
      'en': 'Search all entries by name, number, amount or note',
    },
    'no_search_results': {
      'bn': 'মিলে যাওয়া কোনো এন্ট্রি নেই',
      'en': 'No matching entries',
    },
    'entry_search_offline': {
      'bn': 'ইন্টারনেট নেই — সব এন্ট্রি খুঁজতে ইন্টারনেট লাগবে',
      'en': 'No internet — searching all entries needs internet',
    },
    'sort_due': {
      'bn': 'বাকি বেশি',
      'en': 'Most due first',
    },
    'sort_name': {
      'bn': 'নাম অনুযায়ী',
      'en': 'By name',
    },
    'no_customers': {
      'bn': 'কোনো কাস্টমার নেই',
      'en': 'No customers yet',
    },
    'old_due_days': {
      'bn': '{days} দিনের বকেয়া',
      'en': '{days} days overdue',
    },
    'due_amount': {
      'bn': 'বাকি {amount}',
      'en': 'Due {amount}',
    },
    'remind_tooltip': {
      'bn': 'বাকির রিমাইন্ডার পাঠান',
      'en': 'Send due reminder',
    },
    // ----- সেটিংস -----
    'settings_backup': {
      'bn': 'সেটিংস ও ব্যাকআপ',
      'en': 'Settings & backup',
    },
    'language_section': {
      'bn': 'ভাষা',
      'en': 'Language',
    },
    'appearance': {
      'bn': 'দেখতে কেমন',
      'en': 'Appearance',
    },
    'dark_mode': {
      'bn': 'ডার্ক মোড',
      'en': 'Dark mode',
    },
    'dark_mode_sub': {
      'bn': 'রাতে চোখে আরাম — গাঢ় পর্দা',
      'en': 'Easier on the eyes at night — dark screen',
    },
    'notifications': {
      'bn': 'নোটিফিকেশন',
      'en': 'Notifications',
    },
    'notify_new_entries': {
      'bn': 'নতুন এন্ট্রির জানান',
      'en': 'New entry alerts',
    },
    'notify_new_entries_sub': {
      'bn': 'কাস্টমার নতুন বাকি/জমা দিলে ফোনে জানান আসবে (প্রতি ১৫ মিনিটে যাচাই হয়)',
      'en':
          "You'll be notified when a customer adds a new credit or payment (checked every 15 minutes)",
    },
    'backup_ownership_title': {
      'bn': 'ব্যাকআপের মালিকানা — ভালো করে পড়ুন',
      'en': 'Who owns the backup — read carefully',
    },
    'scope_owner': {
      'bn': 'আপনি মালিক — আপনার ব্যাকআপে সব ডাটা থাকবে।',
      'en': 'You are the owner — your backup holds all data.',
    },
    'scope_shopkeeper': {
      'bn': 'আপনি দোকানদার — আপনার ব্যাকআপে শুধু আপনার দোকানের কাস্টমার ও তাদের হিসাব থাকবে।',
      'en':
          "You are a shopkeeper — your backup holds only your shop's customers and their ledgers.",
    },
    'scope_customer': {
      'bn': 'আপনি কাস্টমার — আপনার ব্যাকআপে শুধু আপনার নিজের হিসাব থাকবে।',
      'en': 'You are a customer — your backup holds only your own ledger.',
    },
    'backup_ownership_body': {
      'bn':
          '• প্রত্যেকের ব্যাকআপ যায় শুধু তার নিজের Google Drive-এ — অন্য কারো Drive-এ নয়, মালিকের Drive-এও নয়।\n• {scope}\n• মালিক সবার ডাটা দেখেন সার্ভারের প্যানেল থেকে — অন্যের Google Drive খুলে নয়। তিনি কখনো আপনার Drive ফাইল দেখতে পান না।\n• রিস্টোরের সময়ও একই নিয়ম: আপনি শুধু নিজের দেখার অধিকারের ডাটাই ফেরত পাবেন।\n• প্রতিদিন রাত ১২টায় (০০:০০, Asia/Dhaka) অটো-ব্যাকআপ আপনার নিজের কানেক্ট করা Drive-এ যায়।',
      'en':
          "• Everyone's backup goes only to their own Google Drive — never to someone else's Drive, not even the owner's.\n• {scope}\n• The owner sees everyone's data from the server panel — never by opening anyone's Google Drive. He can never see your Drive files.\n• The same rule applies to restore: you only get back the data you have the right to see.\n• Every day at midnight (00:00, Asia/Dhaka) auto-backup goes to your own connected Drive.",
    },
    'drive_backup': {
      'bn': 'Google Drive ব্যাকআপ',
      'en': 'Google Drive backup',
    },
    'drive_not_connected': {
      'bn': 'গুগল অ্যাকাউন্ট কানেক্ট করা নেই',
      'en': 'No Google account connected',
    },
    'drive_connected': {
      'bn': 'কানেক্টেড: {email}',
      'en': 'Connected: {email}',
    },
    'last_backup_none': {
      'bn': 'শেষ ব্যাকআপ: এখনো হয়নি',
      'en': 'Last backup: not yet',
    },
    'last_backup': {
      'bn': 'শেষ ব্যাকআপ: {info}',
      'en': 'Last backup: {info}',
    },
    'backup_queued': {
      'bn': 'একটি ব্যাকআপ কিউয়ে আছে',
      'en': 'A backup is queued',
    },
    'connect_gmail': {
      'bn': 'জিমেইল বেছে কানেক্ট করুন',
      'en': 'Choose Gmail to connect',
    },
    'change_gmail': {
      'bn': 'অন্য জিমেইলে বদলান',
      'en': 'Switch Gmail',
    },
    'disconnect': {
      'bn': 'বিচ্ছিন্ন করুন',
      'en': 'Disconnect',
    },
    'backup_now': {
      'bn': 'এখনই ব্যাকআপ করুন',
      'en': 'Back up now',
    },
    'restore_drive': {
      'bn': 'Drive থেকে রিস্টোর',
      'en': 'Restore from Drive',
    },
    'drive_setup_title': {
      'bn': 'Google সেটআপের ধাপ (OAuth Client ID না থাকলে)',
      'en': "Google setup steps (if you don't have an OAuth Client ID)",
    },
    'drive_setup_body': {
      'bn':
          '১. Google Cloud Console (console.cloud.google.com) খুলে নতুন প্রজেক্ট বানান।\n২. APIs & Services → OAuth consent screen: External, অ্যাপের নাম "হিসাব ঘর" দিন।\n৩. Credentials → Create Credentials → OAuth client ID → Android।\n৪. Package name: com.swaptech.hisabghor, SHA-1: রিলিজ কীস্টোরের SHA-1 দিন।\n৫. Google Drive API চালু করুন।\n৬. google-services.json ডাউনলোড করে app/android/app/ ফোল্ডারে রাখুন, আবার APK বানান।\nএই সেটআপ না হওয়া পর্যন্ত Drive ব্যাকআপ কাজ করবে না, তবে সার্ভার সিঙ্ক ও লোকাল হিসাব ঠিকই চলবে।',
      'en':
          '1. Open Google Cloud Console (console.cloud.google.com) and create a new project.\n2. APIs & Services → OAuth consent screen: External, set the app name to "Hisab Ghor".\n3. Credentials → Create Credentials → OAuth client ID → Android.\n4. Package name: com.swaptech.hisabghor, SHA-1: enter the release keystore SHA-1.\n5. Enable the Google Drive API.\n6. Download google-services.json, put it in the app/android/app/ folder, and build the APK again.\nDrive backup will not work until this setup is done, but server sync and the local ledger will work fine.',
    },
    'daily_backup': {
      'bn': 'দৈনিক অটো-ব্যাকআপ',
      'en': 'Daily auto-backup',
    },
    'auto_backup_daily': {
      'bn': 'প্রতিদিন অটো-ব্যাকআপ',
      'en': 'Auto-backup every day',
    },
    'auto_backup_sub': {
      'bn': 'সময়: {time} (Asia/Dhaka) — শুধু ইন্টারনেট থাকলে',
      'en': 'Time: {time} (Asia/Dhaka) — only with internet',
    },
    'change_backup_time': {
      'bn': 'ব্যাকআপের সময় বদলান',
      'en': 'Change backup time',
    },
    'current_time': {
      'bn': 'বর্তমান: {time}',
      'en': 'Current: {time}',
    },
    'json_export_import': {
      'bn': 'JSON এক্সপোর্ট / ইমপোর্ট',
      'en': 'JSON export / import',
    },
    'export_json': {
      'bn': 'JSON ফাইলে এক্সপোর্ট',
      'en': 'Export to JSON file',
    },
    'import_json': {
      'bn': 'JSON থেকে ইমপোর্ট',
      'en': 'Import from JSON',
    },
    'settings_footer_note': {
      'bn':
          'নোট: ভবিষ্যতে ক্লাউড সিঙ্ক সার্ভারেই থাকবে (VPS/Supabase)। Google Drive শুধু প্রত্যেকের নিজের ব্যক্তিগত ব্যাকআপের জায়গা।',
      'en':
          'Note: cloud sync will stay on the server in the future (VPS/Supabase). Google Drive is only each person\'s own private backup space.',
    },
    'drive_connected_msg': {
      'bn': 'কানেক্ট হয়েছে: {email} — ব্যাকআপ শুধু এই অ্যাকাউন্টের Drive-এ যাবে',
      'en': "Connected: {email} — backups will go only to this account's Drive",
    },
    'drive_connect_failed': {
      'bn':
          'গুগল কানেক্ট হয়নি: {error}\n\nমালিক প্যানেলে (ওয়েবসাইটে) Google OAuth Client ID দেওয়া আছে কি না দেখুন। না থাকলে উপরে Client ID দিন (একবার), তারপর আবার কানেক্ট করুন — তখন ফোনের জিমেইল তালিকা সরাসরি আসবে। সার্ভার সিঙ্ক ও লোকাল হিসাব এতে বন্ধ হবে না।',
      'en':
          'Google connect failed: {error}\n\nCheck whether the Google OAuth Client ID is set in the owner panel (website). If not, enter the Client ID above (once), then connect again — your phone\'s Gmail list will appear directly. Server sync and the local ledger will keep working.',
    },
    'no_backups_found': {
      'bn': 'আপনার Drive-এ কোনো ব্যাকআপ পাওয়া যায়নি',
      'en': 'No backup found in your Drive',
    },
    'which_backup_restore': {
      'bn': 'কোন ব্যাকআপ রিস্টোর করবেন?',
      'en': 'Which backup do you want to restore?',
    },
    'restore_done': {
      'bn': 'রিস্টোর সম্পন্ন — শুধু আপনার দেখার অধিকারের ডাটা ফেরানো হয়েছে',
      'en': 'Restore complete — only the data you have the right to see was brought back',
    },
    'restore_failed': {
      'bn': 'রিস্টোর হয়নি: {error}',
      'en': 'Restore failed: {error}',
    },
    'backup_failed': {
      'bn': 'ব্যাকআপ হয়নি: {error}',
      'en': 'Backup failed: {error}',
    },
    'file_saved': {
      'bn': 'ফাইল সংরক্ষিত: {path}',
      'en': 'File saved: {path}',
    },
    'json_restore_done': {
      'bn': 'JSON থেকে রিস্টোর সম্পন্ন',
      'en': 'Restored from JSON',
    },
    // ----- মাসিক রিপোর্ট -----
    'monthly_report': {
      'bn': 'মাসিক রিপোর্ট',
      'en': 'Monthly report',
    },
    'send_report_pdf': {
      'bn': 'রিপোর্ট PDF পাঠান',
      'en': 'Send report PDF',
    },
    'net': {
      'bn': 'নিট',
      'en': 'Net',
    },
    'total_transactions': {
      'bn': 'মোট লেনদেন: {count}টি',
      'en': 'Total transactions: {count}',
    },
    'no_transactions_month': {
      'bn': 'এই মাসে কোনো লেনদেন নেই',
      'en': 'No transactions this month',
    },
    'transactions_count': {
      'bn': '{count}টি লেনদেন',
      'en': '{count} transactions',
    },
    'baki_amount': {
      'bn': 'বাকি {amount}',
      'en': 'Due {amount}',
    },
    'joma_amount': {
      'bn': 'জমা {amount}',
      'en': 'Paid {amount}',
    },
    // ----- খরচের খাতা -----
    'expense_book': {
      'bn': 'খরচের খাতা',
      'en': 'Expense book',
    },
    'add_expense': {
      'bn': 'খরচ যোগ করুন',
      'en': 'Add expense',
    },
    'new_expense': {
      'bn': 'নতুন খরচ',
      'en': 'New expense',
    },
    'expense_type': {
      'bn': 'খরচের ধরন',
      'en': 'Expense type',
    },
    'note_short': {
      'bn': 'নোট',
      'en': 'Note',
    },
    'expense_saved': {
      'bn': 'খরচ সংরক্ষিত হয়েছে',
      'en': 'Expense saved',
    },
    'expense_save_failed': {
      'bn': 'সার্ভারে সংরক্ষণ হয়নি: {error}',
      'en': 'Could not save to the server: {error}',
    },
    'delete_expense_title': {
      'bn': 'খরচ মুছবেন?',
      'en': 'Delete this expense?',
    },
    'month_total_expense': {
      'bn': 'এই মাসের মোট খরচ',
      'en': "This month's total expense",
    },
    'no_expenses_month': {
      'bn': 'এই মাসে কোনো খরচ নেই',
      'en': 'No expenses this month',
    },
    'cat_rent': {
      'bn': 'ভাড়া',
      'en': 'Rent',
    },
    'cat_electricity': {
      'bn': 'বিদ্যুৎ',
      'en': 'Electricity',
    },
    'cat_goods': {
      'bn': 'মালামাল',
      'en': 'Goods',
    },
    'cat_transport': {
      'bn': 'যাতায়াত',
      'en': 'Transport',
    },
    'cat_other': {
      'bn': 'অন্যান্য',
      'en': 'Other',
    },
    // ----- ফোর্স আপডেট -----
    'unknown_install_perm': {
      'bn':
          'ফোনের সেটিংসে গিয়ে এই অ্যাপের জন্য "অজানা অ্যাপ ইনস্টল" চালু করুন, তারপর আবার চাপুন।',
      'en':
          'Go to your phone\'s settings and turn on "Install unknown apps" for this app, then try again.',
    },
    'download_failed': {
      'bn': 'ডাউনলোড হয়নি — নেট দেখে আবার চাপুন।',
      'en': 'Download failed — check your internet and try again.',
    },
    'update_available': {
      'bn': 'নতুন সংস্করণ এসেছে',
      'en': 'A new version is available',
    },
    'update_body': {
      'bn':
          'হিসাব ঘর {version} এসেছে। নতুন ফিচার পেতে এখনই আপডেট করুন — আপডেট না করলে অ্যাপ চলবে না।',
      'en':
          'Hisab Ghor {version} is here. Update now to get the new features — the app won\'t run until you update.',
    },
    'downloading': {
      'bn': 'ডাউনলোড হচ্ছে… {progress}%',
      'en': 'Downloading… {progress}%',
    },
    'update_now': {
      'bn': 'এখনই আপডেট করুন',
      'en': 'Update now',
    },
    'install_now': {
      'bn': 'ইনস্টল করুন',
      'en': 'Install now',
    },
    'install_ready': {
      'bn': 'ডাউনলোড শেষ হয়েছে — ইনস্টল করুন',
      'en': 'Download finished — install now',
    },
    'install_opening': {
      'bn': 'ইনস্টলের পর্দা খুলছে…',
      'en': 'Opening the installer…',
    },
    'install_not_opening': {
      'bn': 'ইনস্টলের পর্দা না খুললে নিচের বোতাম চাপুন',
      'en': 'If the installer doesn\'t open, tap the button below',
    },
    'install_failed': {
      'bn': 'ইনস্টল শুরু হয়নি — আবার চাপুন।',
      'en': 'Install didn\'t start — try again.',
    },
    'grant_permission': {
      'bn': 'অনুমতি দিন',
      'en': 'Allow',
    },
    'recheck': {
      'bn': 'আবার চেক করুন',
      'en': 'Check again',
    },
    'try_again': {
      'bn': 'আবার চেষ্টা করুন',
      'en': 'Try again',
    },
    'redownload': {
      'bn': 'আবার ডাউনলোড করুন',
      'en': 'Download again',
    },
    'open_settings': {
      'bn': 'সেটিংস খুলুন',
      'en': 'Open settings',
    },
    // ----- পারমিশন (শুরুর স্ক্রিন + Settings) -----
    'permissions_title': {
      'bn': 'পারমিশন',
      'en': 'Permissions',
    },
    'permissions_open': {
      'bn': 'ফোনের সেটিংসে পারমিশন বদলান',
      'en': 'Change permissions in phone settings',
    },
    'permissions_sub': {
      'bn': 'নোটিফিকেশন, SMS, ক্যামেরা, গ্যালারি আর আপডেট ইনস্টলের অনুমতি',
      'en': 'Permissions for notifications, SMS, camera, gallery and update install',
    },
    'perm_setup_title': {
      'bn': 'অনুমতি দিন',
      'en': 'Allow permissions',
    },
    'perm_setup_body': {
      'bn':
          'এই সুবিধাগুলো ঠিকমতো চালাতে নিচের অনুমতিগুলো লাগবে। কোনোটা না দিলেও অ্যাপ চলবে — ওই সুবিধা ব্যবহারের সময় আবার চাওয়া হবে।',
      'en':
          'These permissions are needed for the features below. The app will still work if you skip any — you\'ll be asked again when you use that feature.',
    },
    'perm_continue': {
      'bn': 'চালিয়ে যান',
      'en': 'Continue',
    },
    'perm_granted': {
      'bn': 'দেওয়া আছে',
      'en': 'Allowed',
    },
    'perm_denied_settings': {
      'bn': 'সেটিংস থেকে চালু করতে হবে — সেটিংস খুলুন',
      'en': 'Turn it on from settings — open settings',
    },
    'perm_notify_title': {
      'bn': 'নোটিফিকেশন',
      'en': 'Notifications',
    },
    'perm_notify_reason': {
      'bn': 'নতুন বাকি/জমা আর রিমাইন্ডারের খবর পাবেন',
      'en': 'Get notified about new entries and reminders',
    },
    'perm_sms_title': {
      'bn': 'SMS পড়া ও পাঠানো',
      'en': 'Read & send SMS',
    },
    'perm_sms_reason': {
      'bn': 'বিকাশ/নগদে টাকা এলে জমা ধরা যাবে, আর অটো রিমাইন্ডার পাঠানো যাবে',
      'en': 'Detect bKash/Nagad payments and send auto reminders',
    },
    'perm_camera_title': {
      'bn': 'ক্যামেরা',
      'en': 'Camera',
    },
    'perm_camera_reason': {
      'bn': 'QR হিসাব কার্ড স্ক্যান করতে লাগবে',
      'en': 'Needed to scan QR cards',
    },
    'perm_photos_title': {
      'bn': 'ছবি ও গ্যালারি',
      'en': 'Photos & gallery',
    },
    'perm_photos_reason': {
      'bn': 'বিকাশ/নগদ জমার পেমেন্টের ছবি জুড়তে লাগবে',
      'en': 'Needed to attach payment screenshots to bKash/Nagad deposits',
    },
    'perm_install_title': {
      'bn': 'অজানা অ্যাপ ইনস্টল',
      'en': 'Install unknown apps',
    },
    'perm_install_reason': {
      'bn': 'নতুন সংস্করণ অ্যাপের ভিতরেই ইনস্টল করতে লাগবে',
      'en': 'Needed to install new versions inside the app',
    },
    // ----- আপডেট চেক (Settings) -----
    'update_section': {
      'bn': 'অ্যাপ আপডেট',
      'en': 'App update',
    },
    'current_version': {
      'bn': 'বর্তমান সংস্করণ: {version}',
      'en': 'Current version: {version}',
    },
    'check_update': {
      'bn': 'আপডেট চেক করুন',
      'en': 'Check for updates',
    },
    'update_latest': {
      'bn': 'আপনার অ্যাপ সর্বশেষ সংস্করণে আছে',
      'en': 'Your app is up to date',
    },
    'update_found': {
      'bn': 'নতুন সংস্করণ {version} এসেছে — হোমে গেলে আপডেট করতে পারবেন',
      'en': 'New version {version} is available — go to Home to update',
    },
    'update_check_failed': {
      'bn': 'আপডেট চেক করা যায়নি — নেট দেখে আবার চাপুন',
      'en': 'Could not check for updates — check your internet and try again',
    },
    // ----- পেমেন্টের ছবি (শুধু বিকাশ/নগদ জমা) -----
    'proof_image': {
      'bn': 'পেমেন্টের ছবি',
      'en': 'Payment photo',
    },
    'proof_add': {
      'bn': 'পেমেন্টের ছবি যোগ করুন',
      'en': 'Add payment photo',
    },
    'proof_change': {
      'bn': 'ছবি বদলান',
      'en': 'Change photo',
    },
    'proof_remove': {
      'bn': 'ছবি সরান',
      'en': 'Remove photo',
    },
    'proof_pick_failed': {
      'bn': 'ছবি বাছা যায়নি — আবার চেষ্টা করুন',
      'en': 'Could not pick the photo — try again',
    },
    'proof_load_failed': {
      'bn': 'ছবি খোলা যায়নি — নেট দেখে আবার চেষ্টা করুন',
      'en': 'Could not open the photo — check your internet and try again',
    },
    // ----- PDF -----
    'pdf_ledger_title': {
      'bn': 'হিসাব ঘর — কাস্টমারের হিসাব',
      'en': 'Hisab Ghor — Customer Ledger',
    },
    'pdf_name_mobile': {
      'bn': 'নাম: {name}   •   মোবাইল: {phone}',
      'en': 'Name: {name}   •   Mobile: {phone}',
    },
    'pdf_date': {
      'bn': 'তারিখ: {date}',
      'en': 'Date: {date}',
    },
    'description': {
      'bn': 'বিবরণ',
      'en': 'Description',
    },
    'pdf_monthly_title': {
      'bn': 'মাসিক রিপোর্ট — {month}',
      'en': 'Monthly Report — {month}',
    },
    'pdf_ledger_appbar': {
      'bn': 'হিসাবের PDF',
      'en': 'Ledger PDF',
    },
    'pdf_monthly_appbar': {
      'bn': 'মাসিক রিপোর্টের PDF',
      'en': 'Monthly Report PDF',
    },
    'share_pdf': {
      'bn': 'PDF শেয়ার করুন',
      'en': 'Share PDF',
    },
    'share_ledger_text': {
      'bn': '{name}-এর হিসাব — {shop}',
      'en': "{name}'s ledger — {shop}",
    },
    'share_ledger_subject': {
      'bn': 'হিসাব ঘর — {name}',
      'en': 'Hisab Ghor — {name}',
    },
    'share_monthly_text': {
      'bn': 'মাসিক রিপোর্ট — {shop}',
      'en': 'Monthly report — {shop}',
    },
    'share_monthly_subject': {
      'bn': 'হিসাব ঘর — মাসিক রিপোর্ট',
      'en': 'Hisab Ghor — Monthly report',
    },
    'pdf_failed': {
      'bn': 'PDF বানানো যায়নি: {error}',
      'en': 'Could not create the PDF: {error}',
    },
    // ----- নোটিফিকেশন -----
    'notify_title': {
      'bn': 'হিসাব ঘর — নতুন এন্ট্রি',
      'en': 'Hisab Ghor — New entry',
    },
    'notify_baki': {
      'bn': '{amount} বাকি',
      'en': '{amount} due',
    },
    'notify_joma': {
      'bn': '{amount} জমা',
      'en': '{amount} paid',
    },
    'notify_channel': {
      'bn': 'নতুন এন্ট্রি',
      'en': 'New entry',
    },
    'notify_channel_desc': {
      'bn': 'কাস্টমার নতুন বাকি/জমা দিলে জানান',
      'en': 'Notify when a customer adds a new credit or payment',
    },
    // ----- Drive ব্যাকআপ (এরর/মেসেজ) -----
    'google_not_setup': {
      'bn': 'মালিক এখনো Google সেটআপ করেননি — Google ব্যাকআপ চালু করতে মালিকের সাথে যোগাযোগ করুন',
      'en': "The owner hasn't set up Google yet — please contact the owner to enable Google backup",
    },
    'client_id_changed': {
      'bn': 'Client ID বদলেছে — অ্যাপ বন্ধ করে আবার খুলে কানেক্ট করুন',
      'en': 'The Client ID changed — close and reopen the app, then connect',
    },
    'drive_not_supported': {
      'bn': 'এই কম্পিউটারে Google Drive কানেক্ট সমর্থিত নয় — JSON এক্সপোর্ট ব্যবহার করুন',
      'en': 'Google Drive connect is not supported on this computer — use JSON export',
    },
    'drive_token_failed': {
      'bn': 'গুগল থেকে অ্যাক্সেস টোকেন পাওয়া যায়নি — OAuth Client ID সেটআপ করুন (Settings দেখুন)',
      'en': 'Could not get an access token from Google — set up the OAuth Client ID (see Settings)',
    },
    'drive_folder_find_failed': {
      'bn': 'Drive ফোল্ডার খুঁজতে ব্যর্থ ({code})',
      'en': 'Failed to find the Drive folder ({code})',
    },
    'drive_folder_create_failed': {
      'bn': 'Drive ফোল্ডার বানাতে ব্যর্থ ({code})',
      'en': 'Failed to create the Drive folder ({code})',
    },
    'backup_queued_login': {
      'bn': 'কিউয়ে আছে — গুগল লগইন মেয়াদ শেষ, অ্যাপ খুলে আবার কানেক্ট করুন',
      'en': 'Queued — Google login expired; open the app and connect again',
    },
    'backup_queued_msg': {
      'bn': 'কিউয়ে রাখা হয়েছে — ইন্টারনেট/গুগল লগইন পেলে আপলোড হবে',
      'en': 'Queued — will upload when internet/Google login is available',
    },
    'drive_upload_failed': {
      'bn': 'Drive আপলোড ব্যর্থ ({code}) — কিউয়ে রাখা হয়েছে',
      'en': 'Drive upload failed ({code}) — queued',
    },
    'backup_success_status': {
      'bn': 'সফল — নিজের Google Drive-এ ({file})',
      'en': 'Success — in your own Google Drive ({file})',
    },
    'backup_success_msg': {
      'bn': 'ব্যাকআপ সফল — আপনার নিজের Google Drive-এর Hisab Ghor ফোল্ডারে গেছে',
      'en': 'Backup successful — saved to the Hisab Ghor folder in your own Google Drive',
    },
    'drive_login_expired': {
      'bn': 'গুগল লগইন মেয়াদ শেষ — আবার কানেক্ট করুন',
      'en': 'Google login expired — connect again',
    },
    'drive_list_failed': {
      'bn': 'ব্যাকআপ তালিকা আনতে ব্যর্থ ({code})',
      'en': 'Failed to fetch the backup list ({code})',
    },
    'drive_download_failed': {
      'bn': 'ব্যাকআপ ডাউনলোড ব্যর্থ ({code})',
      'en': 'Failed to download the backup ({code})',
    },
    'drive_backup_desc': {
      'bn': 'হিসাব ঘর ব্যাকআপ — {scope} — {name} ({phone})',
      'en': 'Hisab Ghor backup — {scope} — {name} ({phone})',
    },
    'scope_own': {
      'bn': 'শুধু আমার নিজের হিসাব',
      'en': 'Only my own ledger',
    },
    'scope_shop': {
      'bn': 'আমার দোকানের সব কাস্টমারের হিসাব',
      'en': "My shop's customers and their ledgers",
    },
    'scope_all': {
      'bn': 'সব দোকান ও সব কাস্টমারের হিসাব',
      'en': "All shops and all customers' ledgers",
    },
    // ----- অটো-ব্যাকআপ (ব্যাকগ্রাউন্ড) -----
    'auto_backup_note': {
      'bn': 'অ্যাপ খুললে এই কিউয়ের ব্যাকআপ আপনার নিজের Google Drive-এ আপলোড হবে।',
      'en': 'When you open the app, this queued backup will upload to your own Google Drive.',
    },
    'auto_backup_queued': {
      'bn': 'কিউয়ে আছে — অ্যাপ খুললে আপনার নিজের Google Drive-এ আপলোড হবে',
      'en': 'Queued — will upload to your own Google Drive when you open the app',
    },
    // ----- সিঙ্ক / সার্ভার -----
    'server_error': {
      'bn': 'সার্ভার ত্রুটি ({code})',
      'en': 'Server error ({code})',
    },
    'server_error_plain': {
      'bn': 'সার্ভার ত্রুটি',
      'en': 'Server error',
    },
    'sync_done': {
      'bn': 'সিঙ্ক সম্পন্ন',
      'en': 'Sync complete',
    },
    'sync_offline': {
      'bn': 'ইন্টারনেট নেই — পরে আবার চেষ্টা করুন',
      'en': 'No internet — please try again later',
    },
    'sync_done_pending': {
      'bn': 'সিঙ্ক সম্পন্ন — তবে {count}টি এন্ট্রি এখনো পাঠানো যায়নি, পরে আবার সিঙ্ক করুন',
      'en': 'Sync complete — but {count} entries could not be sent yet, sync again later',
    },
    'syncing': {
      'bn': 'সিঙ্ক হচ্ছে…',
      'en': 'Syncing…',
    },
    // ----- মালিক নোটিশ -----
    'owner_panel_title': {
      'bn': 'প্যানেল অ্যাপে নেই',
      'en': 'Panel is not in the app',
    },
    'owner_panel_body': {
      'bn':
          '{name} — আপনি মালিক। সবার ডাটা দেখতে, এডিট/ডিলিট করতে ও পিন রিসেট করতে ওয়েবসাইটের প্যানেল ব্যবহার করুন।',
      'en':
          '{name} — you are the owner. Use the website panel to view, edit or delete everyone\'s data and reset PINs.',
    },
    'owner_panel_note': {
      'bn': 'অ্যাপটি শুধু কাস্টমার ও দোকানদারের জন্য।',
      'en': 'This app is only for customers and shopkeepers.',
    },
    'tooltip_sync': {
      'bn': 'সার্ভার থেকে সিঙ্ক',
      'en': 'Sync from server',
    },
    // ----- v1.3.0 -----
    'total_customers': {
      'bn': 'মোট কাস্টমার',
      'en': 'Total customers',
    },
    'all_due_pdf': {
      'bn': 'সব বাকির PDF',
      'en': 'All dues PDF',
    },
    'remind_all': {
      'bn': 'সবাইকে রিমাইন্ডার',
      'en': 'Remind everyone',
    },
    'no_due': {
      'bn': 'কারো বাকি নেই',
      'en': 'No one has dues',
    },
    'remind_all_header': {
      'bn': '{count} জনের বাকি আছে, মোট {amount}',
      'en': '{count} people owe, total {amount}',
    },
    'due_list_title': {
      'bn': 'সব বাকির তালিকা',
      'en': 'All dues list',
    },
    'pdf_due_list_title': {
      'bn': 'বাকির তালিকা',
      'en': 'Dues list',
    },
    'share_due_text': {
      'bn': 'বাকির তালিকা — {shop}',
      'en': 'Dues list — {shop}',
    },
    'share_due_subject': {
      'bn': 'বাকির তালিকা',
      'en': 'Dues list',
    },
    'pdf_phone': {
      'bn': 'ফোন: {phone}',
      'en': 'Phone: {phone}',
    },
    'pdf_address': {
      'bn': 'ঠিকানা: {address}',
      'en': 'Address: {address}',
    },
    'receipt_title': {
      'bn': 'জমার রসিদ',
      'en': 'Payment receipt',
    },
    'receipt_shop': {
      'bn': 'দোকান: {shop}',
      'en': 'Shop: {shop}',
    },
    'receipt_customer': {
      'bn': 'কাস্টমার: {name}',
      'en': 'Customer: {name}',
    },
    'receipt_amount': {
      'bn': 'জমার পরিমাণ: {amount}',
      'en': 'Paid amount: {amount}',
    },
    'receipt_method': {
      'bn': 'মাধ্যম: {method}',
      'en': 'Method: {method}',
    },
    'receipt_date': {
      'bn': 'তারিখ: {date}',
      'en': 'Date: {date}',
    },
    'receipt_balance': {
      'bn': 'জমার পরের বাকি: {amount}',
      'en': 'Balance after payment: {amount}',
    },
    'receipt_advance': {
      'bn': 'জমার পরের অগ্রিম: {amount}',
      'en': 'Advance after payment: {amount}',
    },
    'share_receipt': {
      'bn': 'শেয়ার করুন',
      'en': 'Share',
    },
    'send_receipt_pdf': {
      'bn': 'PDF পাঠান',
      'en': 'Send PDF',
    },
    'close': {
      'bn': 'বন্ধ করুন',
      'en': 'Close',
    },
    'receipt_share_text': {
      'bn': 'জমার রসিদ — {shop}\nকাস্টমার: {name}\nজমা: {amount} ({method})\nকথায়: {words}\nতারিখ: {date}\nজমার পরের বাকি: {balance}',
      'en': 'Payment receipt — {shop}\nCustomer: {name}\nPaid: {amount} ({method})\nIn words: {words}\nDate: {date}\nBalance after payment: {balance}',
    },
    'receipt_share_text_advance': {
      'bn': 'জমার রসিদ — {shop}\nকাস্টমার: {name}\nজমা: {amount} ({method})\nকথায়: {words}\nতারিখ: {date}\nজমার পরের অগ্রিম: {balance}',
      'en': 'Payment receipt — {shop}\nCustomer: {name}\nPaid: {amount} ({method})\nIn words: {words}\nDate: {date}\nAdvance after payment: {balance}',
    },
    'receipt_pdf_subject': {
      'bn': 'জমার রসিদ — {name}',
      'en': 'Payment receipt — {name}',
    },
    'change_pin_title': {
      'bn': 'পিন বদলান',
      'en': 'Change PIN',
    },
    'old_pin': {
      'bn': 'পুরনো পিন',
      'en': 'Old PIN',
    },
    'new_pin': {
      'bn': 'নতুন পিন',
      'en': 'New PIN',
    },
    'new_pin_again': {
      'bn': 'নতুন পিন আবার',
      'en': 'New PIN again',
    },
    'pin_changed': {
      'bn': 'পিন বদলে গেছে',
      'en': 'PIN changed',
    },
    'profile_section': {
      'bn': 'প্রোফাইল',
      'en': 'Profile',
    },
    'shop_address': {
      'bn': 'দোকানের ঠিকানা',
      'en': 'Shop address',
    },
    'profile_saved': {
      'bn': 'প্রোফাইল বদলে গেছে',
      'en': 'Profile updated',
    },
    'call_tooltip': {
      'bn': 'কল করুন',
      'en': 'Call',
    },
    'phone_copied': {
      'bn': 'নম্বর কপি হয়েছে',
      'en': 'Number copied',
    },
    // v1.3.0 — দ্বিতীয় দফার ফিচার (আজকের হিসাব, পরিশোধ চিহ্ন, ফিল্টার, ঠিকানা, সাপ্তাহিক রিপোর্ট)।
    'today_summary': {
      'bn': 'আজকের হিসাব',
      'en': 'Today',
    },
    'today_baki': {
      'bn': 'আজকের বাকি',
      'en': "Today's credit",
    },
    'today_joma': {
      'bn': 'আজকের জমা',
      'en': "Today's deposit",
    },
    'today_transactions': {
      'bn': 'আজকের লেনদেন',
      'en': "Today's transactions",
    },
    'paid_off': {
      'bn': 'পরিশোধ সম্পন্ন',
      'en': 'Paid off',
    },
    'new_customer_title': {
      'bn': 'নতুন কাস্টমার',
      'en': 'New customer',
    },
    'new_customer_body': {
      'bn': '{name} আপনার দোকানে অ্যাকাউন্ট খুলেছে',
      'en': '{name} joined your shop',
    },
    'filter_all': {
      'bn': 'সবাই',
      'en': 'All',
    },
    'filter_due': {
      'bn': 'বাকি আছে',
      'en': 'Has due',
    },
    'filter_paid': {
      'bn': 'বাকি নেই',
      'en': 'No due',
    },
    'address_label': {
      'bn': 'ঠিকানা',
      'en': 'Address',
    },
    'monthly': {
      'bn': 'মাসিক',
      'en': 'Monthly',
    },
    'weekly': {
      'bn': 'সাপ্তাহিক',
      'en': 'Weekly',
    },
    'share_summary_whatsapp': {
      'bn': 'WhatsApp-এ সারাংশ পাঠান',
      'en': 'Share summary on WhatsApp',
    },
    'summary_title_month': {
      'bn': 'মাসের সারাংশ',
      'en': 'Monthly summary',
    },
    'summary_title_week': {
      'bn': 'সপ্তাহের সারাংশ',
      'en': 'Weekly summary',
    },
    'no_transactions_week': {
      'bn': 'এই সপ্তাহে কোনো লেনদেন নেই',
      'en': 'No transactions this week',
    },
    'pdf_customer_address': {
      'bn': 'গ্রাহকের ঠিকানা: {address}',
      'en': 'Customer address: {address}',
    },
    // --- v1.3.2: SMS অটো-জমা, অটো রিমাইন্ডার, স্কোর, দিনের হিসাব, QR ---
    'auto_features_section': {
      'bn': 'স্বয়ংক্রিয় সুবিধা',
      'en': 'Automation',
    },
    'sms_detect_title': {
      'bn': 'SMS পড়ে জমা ধরা',
      'en': 'Detect deposits from SMS',
    },
    'sms_detect_sub': {
      'bn': 'বিকাশ/নগদের "টাকা পেয়েছেন" SMS দেখে জমা ধরবে — চালু করলে SMS পড়ার অনুমতি চাইবে',
      'en': 'Reads bKash/Nagad "money received" SMS to catch deposits — asks for SMS permission when turned on',
    },
    'sms_detect_body': {
      'bn': 'এই SMS-গুলো থেকে জমা পাওয়া গেছে — কোনটা এন্ট্রি করবেন?',
      'en': 'Deposits found in these SMS — which ones should be recorded?',
    },
    'sms_confirm_joma': {
      'bn': 'জমা করুন',
      'en': 'Record deposit',
    },
    'sms_payment_saved': {
      'bn': '{name}র জমা এন্ট্রি হয়েছে',
      'en': '{name}’s deposit recorded',
    },
    'sms_all_done': {
      'bn': 'সব জমা এন্ট্রি করা হয়েছে',
      'en': 'All deposits recorded',
    },
    'sms_auto_note': {
      'bn': 'SMS থেকে অটো ধরা জমা',
      'en': 'Deposit auto-detected from SMS',
    },
    'sms_perm_needed': {
      'bn': 'এই সুবিধার জন্য SMS-এর অনুমতি দিতে হবে',
      'en': 'SMS permission is needed for this feature',
    },
    'sms_ref_match': {
      'bn': "রেফারেন্সে '{ref}' নাম পাওয়া গেছে। {name} — এই কাস্টমারের জমা করব?",
      'en': "Found name '{ref}' in the reference — record a deposit for {name}?",
    },
    'sms_multi_match': {
      'bn': 'একাধিক কাস্টমার মিলেছে — কে পাঠিয়েছে বেছে নিন',
      'en': 'Multiple customers matched — choose who sent it',
    },
    'auto_remind_title': {
      'bn': 'অটো রিমাইন্ডার',
      'en': 'Auto reminder',
    },
    'auto_remind_sub': {
      'bn': 'ঠিক করা দিন-সময়ে বাকি থাকা কাস্টমারদের নিজে SMS পাঠাবে — চালু করলে SMS পাঠানোর অনুমতি চাইবে',
      'en': 'Sends SMS to customers with due balance on your chosen day and time — asks for SMS permission when turned on',
    },
    'auto_remind_days_label': {
      'bn': 'কোন দিন পাঠাবে',
      'en': 'Send on which days',
    },
    'auto_remind_time_label': {
      'bn': 'কোন সময় পাঠাবে',
      'en': 'Send at what time',
    },
    'auto_remind_sms_only': {
      'bn': 'শুধু SMS-এ যাবে — WhatsApp-এ অটো পাঠানো যায় না',
      'en': 'SMS only — automatic WhatsApp messages are not possible',
    },
    'auto_remind_today_title': {
      'bn': 'আজ অটো রিমাইন্ডারের দিন',
      'en': 'Auto reminder day today',
    },
    'auto_remind_today_body': {
      'bn': 'আজ {count} জনের বাকি আছে — এখন SMS পাঠাব?',
      'en': '{count} customers have due balance today — send SMS now?',
    },
    'auto_remind_send': {
      'bn': 'এখনই পাঠান',
      'en': 'Send now',
    },
    'auto_remind_sent': {
      'bn': '{total} জনের মধ্যে {sent} জনকে SMS পাঠানো হয়েছে',
      'en': 'SMS sent to {sent} of {total} customers',
    },
    'auto_remind_notify_title': {
      'bn': 'আজ অটো রিমাইন্ডারের দিন',
      'en': 'Auto reminder day today',
    },
    'auto_remind_notify_body': {
      'bn': 'অ্যাপ খুলে এক চাপে বাকি থাকা কাস্টমারদের SMS পাঠান',
      'en': 'Open the app to send SMS to customers with due balance in one tap',
    },
    'remind_day_min': {
      'bn': 'অন্তত একটা দিন বেছে রাখতে হবে',
      'en': 'At least one day must be selected',
    },
    'later': {
      'bn': 'পরে',
      'en': 'Later',
    },
    'score_title': {
      'bn': 'আচরণ স্কোর',
      'en': 'Behaviour score',
    },
    'score_good': {
      'bn': 'ভালো',
      'en': 'Good',
    },
    'score_ok': {
      'bn': 'মোটামুটি',
      'en': 'Average',
    },
    'score_late': {
      'bn': 'দেরি করে',
      'en': 'Late payer',
    },
    'score_avg_days': {
      'bn': 'গড়ে {days} দিনে শোধ করে',
      'en': 'Pays back in {days} days on average',
    },
    'score_total_paid': {
      'bn': 'এ পর্যন্ত {amount} জমা দিয়েছে',
      'en': 'Has paid {amount} so far',
    },
    'day_close_title': {
      'bn': 'দিনের হিসাব',
      'en': 'Day close',
    },
    'day_baki': {
      'bn': 'মোট বাকি দেওয়া',
      'en': 'Total credit given',
    },
    'day_joma': {
      'bn': 'মোট জমা',
      'en': 'Total deposits',
    },
    'day_expense': {
      'bn': 'খরচ',
      'en': 'Expenses',
    },
    'day_cash_expected': {
      'bn': 'আজ ক্যাশে পাওয়ার কথা',
      'en': 'Cash expected today',
    },
    'day_cash_short': {
      'bn': 'আজ ক্যাশে ঘাটতি',
      'en': 'Cash short today',
    },
    'day_counted_cash': {
      'bn': 'গুনে কত ক্যাশ আছে',
      'en': 'Cash counted in hand',
    },
    'day_matched': {
      'bn': 'মিলেছে',
      'en': 'Matched',
    },
    'day_short': {
      'bn': '{amount} কম',
      'en': '{amount} short',
    },
    'day_extra': {
      'bn': '{amount} বেশি',
      'en': '{amount} extra',
    },
    'qr_card_title': {
      'bn': 'QR হিসাব কার্ড',
      'en': 'QR account card',
    },
    'qr_card_hint': {
      'bn': 'দোকানদার এই QR স্ক্যান করলেই আপনার হিসাব খুলবে',
      'en': 'The shopkeeper can open your ledger by scanning this QR',
    },
    'qr_scan_title': {
      'bn': 'QR স্ক্যান করুন',
      'en': 'Scan QR',
    },
    'qr_scan_hint': {
      'bn': 'কাস্টমারের QR কার্ড ক্যামেরার সামনে ধরুন',
      'en': 'Hold the customer’s QR card in front of the camera',
    },
    'qr_camera_failed': {
      'bn': 'ক্যামেরা চালু করা যায়নি',
      'en': 'Could not start the camera',
    },
    'qr_not_my_customer': {
      'bn': 'এই কাস্টমার আপনার দোকানের নয়',
      'en': 'This customer is not from your shop',
    },
    'qr_share': {
      'bn': 'QR কার্ড শেয়ার করুন',
      'en': 'Share QR card',
    },
    'qr_share_text': {
      'bn': 'আমার হিসাবের QR কার্ড — হিসাব ঘর',
      'en': 'My account QR card — Hisab Ghor',
    },
    'qr_share_failed': {
      'bn': 'শেয়ার করা যায়নি',
      'en': 'Could not share',
    },
    'weekday_sat': {
      'bn': 'শনি',
      'en': 'Sat',
    },
    'weekday_sun': {
      'bn': 'রবি',
      'en': 'Sun',
    },
    'weekday_mon': {
      'bn': 'সোম',
      'en': 'Mon',
    },
    'weekday_tue': {
      'bn': 'মঙ্গল',
      'en': 'Tue',
    },
    'weekday_wed': {
      'bn': 'বুধ',
      'en': 'Wed',
    },
    'weekday_thu': {
      'bn': 'বৃহস্পতি',
      'en': 'Thu',
    },
    'weekday_fri': {
      'bn': 'শুক্র',
      'en': 'Fri',
    },
    'developer_credit': {
      'bn': 'ডেভেলপার: Swap Tech',
      'en': 'Developer: Swap Tech',
    },
    // ----- নিচের ট্যাব (v1.3.3: সাজানো ড্যাশবোর্ড) -----
    'tab_home': {
      'bn': 'হোম',
      'en': 'Home',
    },
    'tab_customers': {
      'bn': 'গ্রাহক',
      'en': 'Customers',
    },
    'tab_settings': {
      'bn': 'সেটিংস',
      'en': 'Settings',
    },
    // ----- ভাসমান নেভিগেশন বার (v1.3.7) -----
    'tab_search': {
      'bn': 'খুঁজুন',
      'en': 'Search',
    },
    'tab_report': {
      'bn': 'রিপোর্ট',
      'en': 'Report',
    },
    'tab_more': {
      'bn': 'আরও',
      'en': 'More',
    },
    'customers_list_title': {
      'bn': 'গ্রাহক তালিকা',
      'en': 'Customer list',
    },
    'your_due': {
      'bn': 'আপনার বাকি',
      'en': 'Your due',
    },
    'your_advance': {
      'bn': 'আপনার অগ্রিম',
      'en': 'Your advance',
    },
    // ----- প্রোফাইল ছবি (v1.3.3) -----
    'change_photo': {
      'bn': 'ছবি বদলান',
      'en': 'Change photo',
    },
    'remove_photo': {
      'bn': 'ছবি সরান',
      'en': 'Remove photo',
    },
    'photo_camera': {
      'bn': 'ক্যামেরা',
      'en': 'Camera',
    },
    'photo_gallery': {
      'bn': 'গ্যালারি',
      'en': 'Gallery',
    },
    'photo_choose': {
      'bn': 'ছবি বেছে নিন',
      'en': 'Choose a photo',
    },
    'photo_uploading': {
      'bn': 'ছবি আপলোড হচ্ছে…',
      'en': 'Uploading photo…',
    },
    'photo_uploaded': {
      'bn': 'ছবি আপলোড হয়েছে',
      'en': 'Photo uploaded',
    },
    'photo_removed': {
      'bn': 'ছবি সরানো হয়েছে',
      'en': 'Photo removed',
    },
    'photo_pick_failed': {
      'bn': 'ছবি নেওয়া যায়নি',
      'en': "Couldn't pick a photo",
    },
    'photo_upload_failed': {
      'bn': 'ছবি আপলোড হয়নি',
      'en': 'Photo upload failed',
    },
    'photo_remove_confirm': {
      'bn': 'প্রোফাইল ছবি সরিয়ে ফেলবেন?',
      'en': 'Remove your profile photo?',
    },
    // ----- কর্মচারী -----
    'employee': {
      'bn': 'কর্মচারী',
      'en': 'Employee',
    },
    'role_employee': {
      'bn': 'কর্মচারী',
      'en': 'Employee',
    },
    'employee_register_hint': {
      'bn': 'যে দোকানে কাজ করবেন, সেই দোকানের কোড দিন। দোকানদার অনুমোদন দিলে লগইন করতে পারবেন।',
      'en': 'Enter the code of the shop you will work at. You can log in after the shopkeeper approves.',
    },
    'pending_approval_title': {
      'bn': 'অনুমোদনের অপেক্ষায়',
      'en': 'Waiting for approval',
    },
    'employees_section': {
      'bn': 'কর্মচারী',
      'en': 'Employees',
    },
    'employees_none': {
      'bn': 'এখনো কোনো কর্মচারী নেই। কর্মচারী নিজে অ্যাপে রেজিস্টার করে দোকান কোড দিলে এখানে আসবে।',
      'en': 'No employees yet. When an employee registers with your shop code, they will appear here.',
    },
    'employee_pending': {
      'bn': 'অনুমোদনের অপেক্ষায়',
      'en': 'Waiting for approval',
    },
    'employee_active': {
      'bn': 'সক্রিয়',
      'en': 'Active',
    },
    'employee_blocked': {
      'bn': 'বন্ধ',
      'en': 'Blocked',
    },
    'approve_btn': {
      'bn': 'অনুমোদন করুন',
      'en': 'Approve',
    },
    'unapprove_btn': {
      'bn': 'অনুমোদন তুলুন',
      'en': 'Remove approval',
    },
    'block_btn': {
      'bn': 'বন্ধ করুন',
      'en': 'Block',
    },
    'unblock_btn': {
      'bn': 'চালু করুন',
      'en': 'Unblock',
    },
    'remove_btn': {
      'bn': 'সরান',
      'en': 'Remove',
    },
    'employee_remove_confirm': {
      'bn': '{name}-কে কর্মচারী থেকে সরিয়ে ফেলবেন? তার দেওয়া এন্ট্রি থেকে যাবে।',
      'en': 'Remove {name} as an employee? Entries they made will stay.',
    },
    'employee_approved_msg': {
      'bn': '{name} অনুমোদন পেয়েছেন — এখন লগইন করতে পারবেন',
      'en': '{name} is approved — they can log in now',
    },
    'employee_waiting_count': {
      'bn': '{count} জন কর্মচারী অনুমোদনের অপেক্ষায়',
      'en': '{count} employee(s) waiting for approval',
    },
    'entry_by': {
      'bn': 'এন্ট্রি দিয়েছেন: {name}',
      'en': 'Entry by: {name}',
    },
    // ----- একাধিক দোকান -----
    'shops_section': {
      'bn': 'আমার দোকানসমূহ',
      'en': 'My shops',
    },
    'add_shop': {
      'bn': 'নতুন দোকান যোগ করুন',
      'en': 'Add a new shop',
    },
    'edit_shop': {
      'bn': 'দোকান বদলান',
      'en': 'Edit shop',
    },
    'current_shop': {
      'bn': 'চলতি দোকান',
      'en': 'Current shop',
    },
    'switch_shop': {
      'bn': 'দোকান বদলান',
      'en': 'Switch shop',
    },
    'shop_added': {
      'bn': 'নতুন দোকান যোগ হয়েছে — কোড {code}',
      'en': 'New shop added — code {code}',
    },
    'shop_saved': {
      'bn': 'দোকানের তথ্য সংরক্ষণ হয়েছে',
      'en': 'Shop saved',
    },
    'shop_customers_count': {
      'bn': '{count} জন গ্রাহক',
      'en': '{count} customer(s)',
    },
    'your_shop': {
      'bn': 'আপনার দোকান',
      'en': 'Your shop',
    },
    // ----- জমা অনুরোধ -----
    'joma_req_title': {
      'bn': 'জমা অনুরোধ',
      'en': 'Payment requests',
    },
    'joma_req_send': {
      'bn': 'জমা দিলাম — অনুরোধ পাঠান',
      'en': 'I paid — send request',
    },
    'joma_req_how': {
      'bn': 'কীভাবে জমা দিলাম?',
      'en': 'How did I pay?',
    },
    'joma_req_trxid': {
      'bn': 'TrxID (থাকলে দিন)',
      'en': 'TrxID (if any)',
    },
    'joma_req_sent': {
      'bn': 'অনুরোধ পাঠানো হয়েছে — দোকানদার অনুমোদন করলেই জমা হয়ে যাবে',
      'en': 'Request sent — it will be added once the shopkeeper approves',
    },
    'joma_req_offline': {
      'bn': 'ইন্টারনেট নেই — জমা অনুরোধ পাঠাতে ইন্টারনেট লাগবে, পরে আবার চেষ্টা করুন',
      'en': 'No internet — sending a payment request needs internet, try again later',
    },
    'joma_req_pending': {
      'bn': 'অপেক্ষমাণ',
      'en': 'Pending',
    },
    'joma_req_approved': {
      'bn': 'অনুমোদিত',
      'en': 'Approved',
    },
    'joma_req_rejected': {
      'bn': 'বাতিল',
      'en': 'Rejected',
    },
    'joma_req_my': {
      'bn': 'আমার জমা অনুরোধ',
      'en': 'My payment requests',
    },
    'joma_req_none': {
      'bn': 'কোনো জমা অনুরোধ নেই',
      'en': 'No payment requests',
    },
    'joma_req_waiting_count': {
      'bn': '{count}টি জমা অনুরোধ অপেক্ষমাণ',
      'en': '{count} payment request(s) pending',
    },
    'joma_req_reject': {
      'bn': 'বাতিল করুন',
      'en': 'Reject',
    },
    'joma_req_approved_msg': {
      'bn': 'অনুমোদন হয়েছে — জমা এন্ট্রি হয়ে গেছে',
      'en': 'Approved — payment entry added',
    },
    'joma_req_rejected_msg': {
      'bn': 'অনুরোধ বাতিল করা হয়েছে',
      'en': 'Request rejected',
    },
    'notify_joma_req_title': {
      'bn': 'নতুন জমা অনুরোধ',
      'en': 'New payment request',
    },
    'notify_joma_req_body': {
      'bn': '{name} {amount} জমার অনুরোধ পাঠিয়েছেন — অনুমোদন করুন',
      'en': '{name} sent a payment request of {amount} — please approve',
    },
    'notify_joma_decided_title': {
      'bn': 'জমা অনুরোধের সিদ্ধান্ত',
      'en': 'Payment request update',
    },
    'notify_joma_approved_body': {
      'bn': 'আপনার {amount} জমা অনুমোদন হয়েছে',
      'en': 'Your payment of {amount} was approved',
    },
    'notify_joma_rejected_body': {
      'bn': 'আপনার {amount} জমার অনুরোধ বাতিল করা হয়েছে',
      'en': 'Your payment request of {amount} was rejected',
    },
    'ok': {
      'bn': 'ঠিক আছে',
      'en': 'OK',
    },
    // ----- v1.3.8: ফিঙ্গারপ্রিন্ট আনলক -----
    'biometric_title': {
      'bn': 'ফিঙ্গারপ্রিন্ট / ফেস আনলক',
      'en': 'Fingerprint / Face unlock',
    },
    'biometric_sub': {
      'bn': 'চালু থাকলে অ্যাপ খুললে ফিঙ্গারপ্রিন্ট বা মুখ দিয়ে খুলবে; পিনও ব্যবহার করা যাবে',
      'en': 'When on, the app opens with fingerprint or face; PIN can still be used',
    },
    'biometric_reason': {
      'bn': 'হিসাব ঘর খুলতে ফিঙ্গারপ্রিন্ট বা মুখ দেখান',
      'en': 'Use fingerprint or face to open Hisab Ghor',
    },
    'biometric_unlock_title': {
      'bn': 'অ্যাপ লক করা আছে',
      'en': 'App is locked',
    },
    'biometric_unlock_body': {
      'bn': 'ফিঙ্গারপ্রিন্ট বা মুখ দিয়ে খুলুন, অথবা পিন দিয়ে লগইন করুন',
      'en': 'Unlock with fingerprint or face, or log in with your PIN',
    },
    'biometric_unlock_btn': {
      'bn': 'ফিঙ্গারপ্রিন্ট দিয়ে খুলুন',
      'en': 'Unlock with fingerprint',
    },
    'biometric_use_pin': {
      'bn': 'পিন দিয়ে লগইন করুন',
      'en': 'Log in with PIN',
    },
    'biometric_failed': {
      'bn': 'খোলা যায়নি — আবার চেষ্টা করুন বা পিন ব্যবহার করুন',
      'en': 'Could not unlock — try again or use your PIN',
    },
    'biometric_enabled_msg': {
      'bn': 'ফিঙ্গারপ্রিন্ট আনলক চালু হয়েছে',
      'en': 'Fingerprint unlock is on',
    },
    // ----- v1.3.8: পিন ভুলে গেলে -----
    'forgot_pin': {
      'bn': 'পিন ভুলে গেছেন?',
      'en': 'Forgot your PIN?',
    },
    'forgot_pin_title': {
      'bn': 'পিন ফিরে পান',
      'en': 'Recover your PIN',
    },
    'forgot_pin_body': {
      'bn': 'আপনার মোবাইল নম্বর দিন — ৬ অঙ্কের কোড WhatsApp-এ, না গেলে SMS-এ পাঠানো হবে',
      'en': 'Enter your mobile number — a 6-digit code will be sent on WhatsApp, or by SMS if that fails',
    },
    'forgot_pin_send': {
      'bn': 'কোড পাঠান',
      'en': 'Send code',
    },
    'forgot_pin_sent': {
      'bn': 'নম্বরটি ঠিক থাকলে কোড পাঠানো হয়েছে — WhatsApp বা SMS-এ দেখুন',
      'en': 'If the number is correct, a code has been sent — check WhatsApp or SMS',
    },
    'forgot_pin_code': {
      'bn': '৬ অঙ্কের কোড',
      'en': '6-digit code',
    },
    'forgot_pin_new': {
      'bn': 'নতুন পিন (৪ সংখ্যা)',
      'en': 'New PIN (4 digits)',
    },
    'forgot_pin_reset': {
      'bn': 'নতুন পিন সেট করুন',
      'en': 'Set new PIN',
    },
    'forgot_pin_done': {
      'bn': 'পিন বদলে গেছে — নতুন পিন দিয়ে লগইন করুন',
      'en': 'PIN changed — log in with your new PIN',
    },
    'forgot_pin_resend': {
      'bn': 'আবার কোড পাঠান',
      'en': 'Send code again',
    },
    // ----- v1.3.8: মুছে ফেলা এন্ট্রি -----
    'deleted_entries': {
      'bn': 'মুছে ফেলা এন্ট্রি',
      'en': 'Deleted entries',
    },
    'deleted_entries_empty': {
      'bn': 'মুছে ফেলা কোনো এন্ট্রি নেই',
      'en': 'No deleted entries',
    },
    'deleted_entries_sub': {
      'bn': 'মুছে ফেলা এন্ট্রি এখানে থাকে — ফেরত আনা যায়, স্থায়ীভাবেও মোছা যায়',
      'en': 'Deleted entries stay here — restore them or delete them permanently',
    },
    'entry_restore': {
      'bn': 'ফেরত আনুন',
      'en': 'Restore',
    },
    'entry_restored': {
      'bn': 'এন্ট্রি ফেরত আনা হয়েছে',
      'en': 'Entry restored',
    },
    'entry_delete_permanent': {
      'bn': 'স্থায়ীভাবে মুছুন',
      'en': 'Delete permanently',
    },
    'entry_delete_permanent_title': {
      'bn': 'স্থায়ীভাবে মুছবেন?',
      'en': 'Delete permanently?',
    },
    'entry_delete_permanent_body': {
      'bn': 'এই এন্ট্রি আর ফেরত আনা যাবে না।',
      'en': 'This entry can never be restored.',
    },
    'entry_deleted_permanent': {
      'bn': 'এন্ট্রি স্থায়ীভাবে মোছা হয়েছে',
      'en': 'Entry deleted permanently',
    },
    'entry_moved_to_deleted': {
      'bn': 'এন্ট্রি মুছে ফেলা তালিকায় গেছে — দরকার হলে ফেরত আনা যাবে',
      'en': 'Entry moved to deleted list — it can be restored if needed',
    },
    // ----- v1.3.8: এন্ট্রির ইতিহাস -----
    'entry_history': {
      'bn': 'এন্ট্রির ইতিহাস',
      'en': 'Entry history',
    },
    'entry_history_empty': {
      'bn': 'এই এন্ট্রির কোনো বদলের ইতিহাস নেই',
      'en': 'No change history for this entry',
    },
    'history_edit': {
      'bn': 'বদলানো হয়েছে',
      'en': 'Edited',
    },
    'history_delete': {
      'bn': 'মুছে ফেলা হয়েছে',
      'en': 'Deleted',
    },
    'history_restore': {
      'bn': 'ফেরত আনা হয়েছে',
      'en': 'Restored',
    },
    'history_by': {
      'bn': '{name} করেছেন',
      'en': 'by {name}',
    },
    'history_before': {
      'bn': 'আগে: {value}',
      'en': 'Before: {value}',
    },
    'history_after': {
      'bn': 'পরে: {value}',
      'en': 'After: {value}',
    },
    // ----- v1.3.8: অফলাইন অপেক্ষমাণ -----
    'pending_sync_list': {
      'bn': 'অফলাইন অপেক্ষমাণ এন্ট্রি',
      'en': 'Pending offline entries',
    },
    'pending_sync_empty': {
      'bn': 'অপেক্ষমাণ কোনো এন্ট্রি নেই — সব সিঙ্ক হয়ে গেছে',
      'en': 'No pending entries — everything is synced',
    },
    'pending_sync_sub': {
      'bn': 'ইন্টারনেট এলে সিঙ্ক করলেই এগুলো সার্ভারে যাবে',
      'en': 'These will go to the server when you sync with internet',
    },
    'pending_sync_count': {
      'bn': '{count}টি এন্ট্রি অপেক্ষমাণ',
      'en': '{count} entry(ies) pending',
    },
    'pending_op_create': {
      'bn': 'নতুন এন্ট্রি',
      'en': 'New entry',
    },
    'pending_op_update': {
      'bn': 'এন্ট্রি বদলানো',
      'en': 'Entry edit',
    },
    'pending_op_delete': {
      'bn': 'এন্ট্রি মোছা',
      'en': 'Entry delete',
    },
    'pending_when': {
      'bn': 'দেওয়া হয়েছে: {time}',
      'en': 'Given: {time}',
    },
    // ----- v1.3.8: কাস্টমার আর্কাইভ -----
    'archived_customers': {
      'bn': 'আর্কাইভ কাস্টমার',
      'en': 'Archived customers',
    },
    'archived_customers_empty': {
      'bn': 'আর্কাইভ করা কোনো কাস্টমার নেই',
      'en': 'No archived customers',
    },
    'archive_customer': {
      'bn': 'আর্কাইভ করুন',
      'en': 'Archive',
    },
    'archive_confirm_title': {
      'bn': 'কাস্টমার আর্কাইভ করবেন?',
      'en': 'Archive this customer?',
    },
    'archive_confirm_body': {
      'bn': '{name} তালিকা থেকে সরে যাবেন, কিন্তু হিসাব/ডাটা সব থাকবে। পরে ফেরত আনা যাবে।',
      'en': '{name} will leave the list, but all records stay. You can bring them back later.',
    },
    'archive_due_warning': {
      'bn': 'সাবধান: এই কাস্টমারের {amount} বাকি আছে!',
      'en': 'Careful: this customer still owes {amount}!',
    },
    'customer_archived': {
      'bn': 'কাস্টমার আর্কাইভ করা হয়েছে',
      'en': 'Customer archived',
    },
    'customer_unarchived': {
      'bn': 'কাস্টমার তালিকায় ফেরত আনা হয়েছে',
      'en': 'Customer brought back to the list',
    },
    'unarchive_customer': {
      'bn': 'তালিকায় ফেরত আনুন',
      'en': 'Bring back to list',
    },

    // ----- v1.4.0: অফলাইনে কাস্টমার যোগ -----
    'customer_created_offline': {
      'bn': 'ইন্টারনেট নেই — কাস্টমার ফোনে জমা থাকল, ইন্টারনেট এলেই সার্ভারে উঠে যাবে',
      'en': 'No internet — the customer is saved on the phone and will go to the server when internet returns',
    },
    'customer_pending_sync': {
      'bn': 'সিঙ্ক বাকি',
      'en': 'Sync pending',
    },
    'pending_op_customer': {
      'bn': 'নতুন কাস্টমার',
      'en': 'New customer',
    },
    'pending_op_note_create': {
      'bn': 'নতুন নোট',
      'en': 'New note',
    },
    'pending_op_note_update': {
      'bn': 'নোট বদলানো',
      'en': 'Note edit',
    },
    'pending_op_note_delete': {
      'bn': 'নোট মোছা',
      'en': 'Note delete',
    },
    'fill_name_phone_pin': {
      'bn': 'নাম, মোবাইল নম্বর আর ৪ সংখ্যার পিন দিন',
      'en': 'Enter name, mobile number and a 4-digit PIN',
    },
    // ----- v1.4.0: একই এন্ট্রি আবার -----
    'repeat_entry': {
      'bn': 'একই এন্ট্রি আবার',
      'en': 'Repeat this entry',
    },
    'repeat_entry_title': {
      'bn': 'একই এন্ট্রি আবার দেবেন?',
      'en': 'Repeat this entry?',
    },
    'repeat_entry_body': {
      'bn': '{type} {amount} আজকের তারিখে নতুন এন্ট্রি হিসেবে যোগ হবে।{note}',
      'en': '{type} {amount} will be added as a new entry with today\'s date.{note}',
    },
    'repeat_entry_done': {
      'bn': 'একই এন্ট্রি আবার দেওয়া হয়েছে',
      'en': 'Entry repeated',
    },
    // ----- v1.4.0: অঙ্ক কথায় -----
    'amount_in_words': {
      'bn': 'কথায়: {words}',
      'en': 'In words: {words}',
    },
    // ----- v1.4.0: আমার নোট -----
    'my_notes': {
      'bn': 'আমার নোট',
      'en': 'My notes',
    },
    'my_notes_sub': {
      'bn': 'শুধু আপনিই দেখতে পাবেন — অন্য কেউ নয়',
      'en': 'Only you can see these — nobody else',
    },
    'my_notes_empty': {
      'bn': 'কোনো নোট নেই। উপরের বোতামে নতুন নোট লিখুন।',
      'en': 'No notes yet. Tap the button above to write one.',
    },
    'new_note': {
      'bn': 'নতুন নোট',
      'en': 'New note',
    },
    'edit_note': {
      'bn': 'নোট বদলান',
      'en': 'Edit note',
    },
    'note_hint': {
      'bn': 'যেমন: কাল রহিমের কাছে যেতে হবে',
      'en': 'e.g. Visit Rahim tomorrow',
    },
    'note_saved': {
      'bn': 'নোট সংরক্ষণ হয়েছে',
      'en': 'Note saved',
    },
    'note_saved_offline': {
      'bn': 'ইন্টারনেট নেই — নোট ফোনে জমা থাকল, পরে সার্ভারে যাবে',
      'en': 'No internet — the note is saved on the phone and will sync later',
    },
    'note_deleted': {
      'bn': 'নোট মুছে ফেলা হয়েছে',
      'en': 'Note deleted',
    },
    'delete_note_title': {
      'bn': 'নোট মুছবেন?',
      'en': 'Delete this note?',
    },
    'write_note_first': {
      'bn': 'আগে নোট লিখুন',
      'en': 'Write the note first',
    },
    // ----- v1.4.0: একসাথে অনেক কাস্টমার -----
    'bulk_add_customers': {
      'bn': 'একসাথে অনেক কাস্টমার',
      'en': 'Add many customers',
    },
    'bulk_add_sub': {
      'bn': 'কন্টাক্ট থেকে বাছুন, অথবা নাম-নম্বরের তালিকা বসান। আগে থেকে থাকা নম্বর বাদ যাবে।',
      'en': 'Pick from contacts, or paste a name-number list. Numbers already added are skipped.',
    },
    'bulk_from_contacts': {
      'bn': 'কন্টাক্ট থেকে বাছুন',
      'en': 'Pick from contacts',
    },
    'bulk_paste_title': {
      'bn': 'তালিকা বসান',
      'en': 'Paste a list',
    },
    'bulk_paste_hint': {
      'bn': 'প্রতি লাইনে একজন — যেমন:\nরহিম 01712345678\nকরিম, 01812345678',
      'en': 'One person per line — e.g.\nRahim 01712345678\nKarim, 01812345678',
    },
    'bulk_add_btn': {
      'bn': 'যোগ করুন',
      'en': 'Add',
    },
    'bulk_result': {
      'bn': '{added} জন যোগ হয়েছে, {skipped} জন বাদ গেছে (আগে থেকে ছিল বা নম্বর ঠিক নয়)',
      'en': '{added} added, {skipped} skipped (already existed or invalid number)',
    },
    'bulk_result_offline': {
      'bn': 'ইন্টারনেট নেই — {added} জন ফোনে জমা থাকল, ইন্টারনেট এলেই সার্ভারে উঠবে। {skipped} জন বাদ গেছে।',
      'en': 'No internet — {added} saved on the phone and will sync later. {skipped} skipped.',
    },
    'bulk_none_found': {
      'bn': 'তালিকায় ঠিকঠাক নাম-নম্বর পাওয়া যায়নি',
      'en': 'No valid name-number found in the list',
    },
    'contacts_search_hint': {
      'bn': 'নাম বা নম্বর খুঁজুন',
      'en': 'Search name or number',
    },
    'contacts_selected': {
      'bn': '{count} জন বাছাই করা হয়েছে',
      'en': '{count} selected',
    },
    'contacts_none': {
      'bn': 'কন্টাক্ট পাওয়া যায়নি, বা অনুমতি দেওয়া হয়নি',
      'en': 'No contacts found, or permission was not given',
    },
    'already_customer': {
      'bn': 'আগে থেকে আছে',
      'en': 'Already added',
    },
    'bulk_pin_note': {
      'bn': 'সবার প্রাথমিক পিন 1234 থাকবে — কাস্টমার পরে বদলে নিতে পারবেন',
      'en': 'Everyone starts with PIN 1234 — customers can change it later',
    },
    // ----- v1.4.0: ওজনের হিসাব -----
    'weight_calc': {
      'bn': 'ওজন দিয়ে হিসাব',
      'en': 'Calculate by weight',
    },
    'weight_qty': {
      'bn': 'পরিমাণ',
      'en': 'Quantity',
    },
    'weight_rate': {
      'bn': 'দর (প্রতি কেজি/লিটার)',
      'en': 'Rate (per kg/litre)',
    },
    'unit_kg': {
      'bn': 'কেজি',
      'en': 'kg',
    },
    'unit_gram': {
      'bn': 'গ্রাম',
      'en': 'gram',
    },
    'unit_litre': {
      'bn': 'লিটার',
      'en': 'litre',
    },
    'unit_ml': {
      'bn': 'মিলিলিটার',
      'en': 'ml',
    },
    // ----- v1.4.0: ভাংতি হিসাব -----
    'change_calc': {
      'bn': 'ভাংতি হিসাব',
      'en': 'Change calculator',
    },
    'change_given': {
      'bn': 'কাস্টমার কত টাকার নোট দিলেন',
      'en': 'Note given by customer',
    },
    'change_return': {
      'bn': 'ফেরত দিতে হবে: {amount}',
      'en': 'Change to return: {amount}',
    },
    'change_short': {
      'bn': 'আরো {amount} দিতে হবে',
      'en': '{amount} more to pay',
    },
    'change_exact': {
      'bn': 'ঠিকঠাক টাকা — ফেরত নেই',
      'en': 'Exact amount — no change',
    },
    // ----- v1.4.0: গোপনীয়তা পর্দা -----
    'privacy_screen': {
      'bn': 'গোপনীয়তা পর্দা',
      'en': 'Privacy screen',
    },
    'privacy_screen_sub': {
      'bn': 'অন্য অ্যাপে গেলে হিসাবের স্ক্রিন ঢাকা থাকবে',
      'en': 'Covers the account screen when you switch apps',
    },
    // ----- v1.4.0: নম্বর বদলানো -----
    'change_phone': {
      'bn': 'নম্বর বদলান',
      'en': 'Change number',
    },
    'change_phone_title': {
      'bn': 'কাস্টমারের নম্বর বদলাবেন?',
      'en': 'Change customer number?',
    },
    'change_phone_body': {
      'bn': 'পুরনো হিসাব সব নতুন নম্বরেই থাকবে। কাস্টমারকে নতুন নম্বর দিয়ে আবার লগইন করতে হবে।',
      'en': 'All old records stay with the new number. The customer will need to log in again with the new number.',
    },
    'new_mobile_number': {
      'bn': 'নতুন মোবাইল নম্বর',
      'en': 'New mobile number',
    },
    'phone_changed': {
      'bn': 'নম্বর বদলানো হয়েছে',
      'en': 'Number changed',
    },
    'phone_invalid': {
      'bn': 'ঠিকঠাক মোবাইল নম্বর দিন (01 দিয়ে শুরু, ১১ সংখ্যা)',
      'en': 'Enter a valid mobile number (starts with 01, 11 digits)',
    },
    'sync_first': {
      'bn': 'আগে সিঙ্ক করুন — এই কাস্টমার এখনো সার্ভারে ওঠেনি',
      'en': 'Sync first — this customer is not on the server yet',
    },
    // ----- v1.4.0: সাহায্য গাইড -----
    'help_guide': {
      'bn': 'সাহায্য',
      'en': 'Help',
    },
    'help_sub': {
      'bn': 'ভিডিও দেখুন, অথবা ধাপে ধাপে লেখা পড়ুন',
      'en': 'Watch the video, or read the steps',
    },
    'help_watch_video': {
      'bn': 'ভিডিও দেখুন',
      'en': 'Watch video',
    },
    'help_video_failed': {
      'bn': 'ভিডিও চলছে না — ইন্টারনেট দেখুন, নিচের লেখা পড়েও বোঝা যাবে',
      'en': 'Video is not playing — check internet; the steps below explain it too',
    },
    'help_customer_title': {
      'bn': 'কাস্টমার যোগ করা',
      'en': 'Adding a customer',
    },
    'help_customer_steps': {
      'bn': '১. নিচের "গ্রাহক" বোতামে যান।\n২. "নতুন কাস্টমার" বোতাম চাপুন।\n৩. নাম, মোবাইল নম্বর আর পিন দিন — অথবা "কন্টাক্ট থেকে যোগ করুন" চাপলে ফোনের কন্টাক্ট থেকে নাম-নম্বর বসে যাবে।\n৪. "তৈরি করুন" চাপুন। ইন্টারনেট না থাকলেও কাস্টমার ফোনে জমা থাকবে, ইন্টারনেট এলেই সার্ভারে উঠে যাবে।\n৫. একসাথে অনেকজন যোগ করতে "একসাথে অনেক কাস্টমার" ব্যবহার করুন।',
      'en': '1. Go to the "Customers" button below.\n2. Tap "New customer".\n3. Enter name, mobile number and PIN — or tap "Add from contacts" to fill from your phone contacts.\n4. Tap "Create". Even without internet the customer stays on the phone and syncs later.\n5. To add many at once, use "Add many customers".',
    },
    'help_entry_title': {
      'bn': 'বাকি / জমা এন্ট্রি দেওয়া',
      'en': 'Giving due / payment entries',
    },
    'help_entry_steps': {
      'bn': '১. গ্রাহক তালিকা থেকে কাস্টমারের নামে চাপুন।\n২. নিচের "এন্ট্রি যোগ করুন" বোতাম চাপুন।\n৩. বাকি না জমা বেছে নিন, টাকার পরিমাণ দিন। জমা হলে ক্যাশ/বিকাশ/নগদ বেছে নিন।\n৪. ওজনে বাকি দিলে "ওজন দিয়ে হিসাব" খুলে পরিমাণ আর দর দিন — টাকা নিজে হিসাব হবে।\n৫. জমা নেওয়ার সময় কাস্টমার বড় নোট দিলে "ভাংতি হিসাব"-এ নোটের টাকা দিলেই ফেরত কত দেখাবে।\n৬. একই এন্ট্রি আবার দিতে এন্ট্রির পাশের আবার-বোতাম চাপুন।',
      'en': '1. Tap the customer name in the list.\n2. Tap "Add entry" below.\n3. Choose due or payment and enter the amount. For payment choose cash/bKash/Nagad.\n4. For weight-based due, open "Calculate by weight" and enter quantity and rate — the amount is calculated for you.\n5. If the customer gives a big note, enter it in "Change calculator" to see the change.\n6. To repeat an entry, tap the repeat button beside it.',
    },
    'help_reminder_title': {
      'bn': 'বাকির রিমাইন্ডার পাঠানো',
      'en': 'Sending due reminders',
    },
    'help_reminder_steps': {
      'bn': '১. যার বাকি আছে, তার নামে চাপুন।\n২. উপরের মেসেজ বোতাম চাপুন।\n৩. SMS বা WhatsApp বেছে নিন — তৈরি মেসেজ খুলবে, পাঠিয়ে দিন।\n৪. সবাইকে একসাথে পাঠাতে হোমের "সবাইকে রিমাইন্ডার" ব্যবহার করুন।\n৫. নির্দিষ্ট দিনে নিজে নিজে মনে করাতে সেটিংসে অটো রিমাইন্ডার চালু করুন।',
      'en': '1. Tap the customer who owes money.\n2. Tap the message button at the top.\n3. Choose SMS or WhatsApp — a ready message opens, just send it.\n4. To remind everyone, use "Remind everyone" on the home screen.\n5. For automatic reminders on set days, turn on auto reminder in Settings.',
    },
    'help_backup_title': {
      'bn': 'Google Drive ব্যাকআপ',
      'en': 'Google Drive backup',
    },
    'help_backup_steps': {
      'bn': '১. "আরও" থেকে সেটিংসে যান।\n২. গুগল ব্যাকআপ অংশে নিজের Gmail বেছে কানেক্ট করুন।\n৩. প্রতিদিন রাত ১২টায় নিজে নিজে ব্যাকআপ হবে (ইন্টারনেট থাকলে)।\n৪. যার যার ব্যাকআপ শুধু তার নিজের Drive-এই থাকে।\n৫. ফোন হারালে নতুন ফোনে লগইন করে সেটিংস থেকে রিস্টোর করুন।',
      'en': '1. Go to Settings from "More".\n2. In the Google backup section, pick your Gmail and connect.\n3. Backup runs automatically every night at 12 (with internet).\n4. Everyone\'s backup stays only in their own Drive.\n5. If you lose your phone, log in on the new phone and restore from Settings.',
    },
    'help_report_title': {
      'bn': 'রিপোর্ট ও হিসাবের PDF',
      'en': 'Reports and account PDF',
    },
    'help_report_steps': {
      'bn': '১. নিচের "রিপোর্ট" বোতামে মাসের হিসাব দেখুন।\n২. কাস্টমারের পেজ থেকে পুরো হিসাব PDF করে WhatsApp-এ পাঠানো যায়।\n৩. হোম থেকে সব বাকির তালিকার PDF-ও বানানো যায়।\n৪. জমা নিলে রসিদ আসে — টাকার অঙ্ক কথায়ও লেখা থাকে।',
      'en': '1. See the monthly report from the "Report" button below.\n2. From a customer page, send the full account as PDF on WhatsApp.\n3. The home screen can also make a PDF of all dues.\n4. Taking a payment shows a receipt — the amount is also written in words.',
    },
    'help_update_title': {
      'bn': 'অ্যাপ আপডেট',
      'en': 'App update',
    },
    'help_update_steps': {
      'bn': '১. নতুন সংস্করণ এলে অ্যাপ নিজেই জানাবে।\n২. "এখনই আপডেট করুন" চাপলে অ্যাপের ভিতরেই ডাউনলোড হবে।\n৩. ডাউনলোড শেষে ইনস্টল চাইবে — ইনস্টল করুন।\n৪. আপডেট না করলে অ্যাপ চলবে না, যাতে কেউ নতুন সুবিধা মিস না করে।\n৫. হিসাব/ডাটা আপডেটে মুছে যায় না।',
      'en': '1. The app tells you when a new version arrives.\n2. Tap "Update now" and it downloads inside the app.\n3. After download it asks to install — install it.\n4. The app will not run without updating, so nobody misses new features.\n5. Your records are not deleted by an update.',
    },
  };
}
