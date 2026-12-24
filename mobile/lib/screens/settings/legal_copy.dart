class LegalSection {
  const LegalSection({required this.title, required this.paragraphs});

  final String title;
  final List<String> paragraphs;
}

class LegalDocument {
  const LegalDocument({
    required this.id,
    required this.title,
    required this.lede,
    required this.sections,
  });

  final String id;
  final String title;
  final String lede;
  final List<LegalSection> sections;
}

const legalUpdated = '21 December 2026';

const privacyDocument = LegalDocument(
  id: 'privacy',
  title: 'Privacy',
  lede: 'TripThrd is a travel social app for trips, threads, posts, and chat.',
  sections: [
    LegalSection(
      title: 'Who this covers',
      paragraphs: [
        'TripThrd is a travel social app at tripthrd.com. This note explains what the product keeps, why it keeps it, and who can see it.',
        'Creating an account, signing in, or using a share link means this note applies to that use.',
      ],
    ),
    LegalSection(
      title: 'Your account',
      paragraphs: [
        'An account holds your email, a password stored as a hash, and the profile you fill in: name, username, photo, and bio. TripThrd does not ask for a birth year.',
        'Signing in with Google gives TripThrd the email Google has verified and the name on that account. TripThrd checks Google’s signed token. It does not see the Google password, and it does not keep a Google access token. You can link Google later from Settings.',
      ],
    ),
    LegalSection(
      title: 'What you post',
      paragraphs: [
        'TripThrd stores the trips you start or join, the thread you write, photos and videos you upload, places you pin, comments, likes, follows, and the posts you publish.',
        'A post without a trip is stored the same way: caption, photos, and an optional place. A share link opens a published post for anyone who has the link.',
        'Chat stores direct messages, group messages, and trip-chat messages, including photos and videos you attach. A deleted message stays in the room as deleted so the conversation still makes sense.',
      ],
    ),
    LegalSection(
      title: 'Who can see your content',
      paragraphs: [
        'A public account can be followed at once. A private account asks you to approve each follow. Until you approve, that person does not see your trips the way a follower does. Your name can still appear in search.',
        'Home shows published posts from you, from people you follow, and from public accounts. Discover shows ongoing and ended trips you are allowed to see. Upcoming trips stay off Discover.',
        'Restrict hides your posts from that person in Home, Discover, and search. Block hides each of you from the other, including search. Trip money is a shared ledger for people on that trip. On Discover, the trip total stays hidden unless the owner turns on Show spend on Discover.',
      ],
    ),
    LegalSection(
      title: 'Location, camera, and photos',
      paragraphs: [
        'The app asks for the camera, photos, videos, or location when you use that feature, not when it opens. Location is used while a map or place picker is open. TripThrd does not track you in the background.',
        'Place search uses Mapbox. Photos and videos you upload are stored with Cloudinary. A place you attach to a post is stored with that post.',
      ],
    ),
    LegalSection(
      title: 'Payments and support',
      paragraphs: [
        'Trip money records who paid and who owes. It does not charge a card. Chip-in on the website is paid through Razorpay Checkout. TripThrd stores the amount, an optional name, and whether the payment succeeded. The card number stays with Razorpay.',
        'A support note is emailed to the TripThrd team. It is not stored as a ticket in the product. Early-access requests store the email, optional name, and platform.',
      ],
    ),
    LegalSection(
      title: 'Who helps run TripThrd',
      paragraphs: [
        'TripThrd uses service providers to run the product: hosting for the site and API, Postgres for the database, Redis for cache, Cloudinary for photos and videos, Mapbox for place search, Google for sign-in, SendGrid for email, Razorpay for chip-in, and Firebase for Android distribution and Google sign-in.',
        'Those providers process data only to provide their service to TripThrd. TripThrd does not sell your profile, your trips, or your email.',
      ],
    ),
    LegalSection(
      title: 'Sessions and the website',
      paragraphs: [
        'The app keeps a short-lived access token and a longer refresh token so you stay signed in. The website uses the same account when you open the Flutter web app. Password-reset links from email open on tripthrd.com.',
        'There is no advertising cookie.',
      ],
    ),
    LegalSection(
      title: 'How long data stays',
      paragraphs: [
        'TripThrd keeps account and content data while the account is open, so the trip, the thread, and the people on it still work.',
        'You can delete your account from Settings. Deletion is refused while a trip still shows that you owe money or are owed money. After deletion, the profile is cleared and the old login stops working. You can sign up again later with the same email. Some records may remain for a short time in backups or where the law requires it.',
      ],
    ),
    LegalSection(
      title: 'Your choices',
      paragraphs: [
        'You can edit your profile, switch a private account on or off, restrict or block someone, leave a trip, and delete your own posts, comments, and uploads within the time limits the app shows.',
        'You can ask for a copy of your data, a correction, or deletion by writing from the Support page. If you cannot sign in, write from the account email.',
      ],
    ),
    LegalSection(
      title: 'Children',
      paragraphs: [
        'TripThrd is not directed at children under 13. If you believe a child under 13 has created an account, write from Support and the account will be removed.',
      ],
    ),
    LegalSection(
      title: 'Changes and contact',
      paragraphs: [
        'The date at the top is the version you are reading. If this note changes, the new date is posted here. Continuing to use TripThrd after a change means the new version applies.',
        'Questions about privacy can go through the Support page at tripthrd.com/support. The rules for using the product are in the Terms.',
      ],
    ),
  ],
);

const termsDocument = LegalDocument(
  id: 'terms',
  title: 'Terms',
  lede: 'Creating an account means you agree to these rules.',
  sections: [
    LegalSection(
      title: 'Agreeing to these rules',
      paragraphs: [
        'These Terms are the rules for using TripThrd. Creating an account, signing in, or using a share link means you agree to them.',
        'If you do not agree, do not use TripThrd.',
      ],
    ),
    LegalSection(
      title: 'What TripThrd is',
      paragraphs: [
        'TripThrd lets you start a trip, write it as a thread, share it with the people on the trip, publish a final post, message people, and keep a shared trip ledger. TripThrd is not a travel agency, not a bank, and not a payment app.',
      ],
    ),
    LegalSection(
      title: 'Your account',
      paragraphs: [
        'You must be at least 13, and old enough to agree to these rules where you live. If you are under 18, a parent or guardian should review these rules with you where the law requires it.',
        'Keep your password to yourself. You are responsible for what happens on your account. Tell us through Support if you think someone else is using it.',
        'One person should keep one account. Do not create an account to evade a block, a restriction, or a deletion.',
      ],
    ),
    LegalSection(
      title: 'What you post',
      paragraphs: [
        'You own the photos, videos, notes, and other content you post. You give TripThrd a license to host, show, and share that content so the product can work: on the trip, on Home, on Discover, in chat, and on a share link, according to your privacy settings.',
        'You must have the right to post what you upload. Do not post someone else’s private photos, a child’s identifying details, or content you do not have permission to share.',
      ],
    ),
    LegalSection(
      title: 'How people should behave',
      paragraphs: [
        'Do not harass, threaten, impersonate, or spam anyone. Do not scrape the product, probe it for weaknesses, or try to see data you are not allowed to see.',
        'Do not post sexual content involving minors, violent threats, or content that is illegal where you are. TripThrd may remove content or suspend an account that breaks these rules.',
        'Restrict and Block are there so you can limit contact. Using those tools does not replace reporting harm through Support.',
      ],
    ),
    LegalSection(
      title: 'Trips, chat, and money',
      paragraphs: [
        'The trip owner invites people and can remove them. A person can leave a trip they do not own. Leave, removal, and account deletion wait if that person’s trip balance is not zero.',
        'Trip money is a shared ledger. Amounts are in the trip currency. TripThrd does not move money between people. Settling up happens outside the app, then someone on the trip records it.',
        'Chip-in on the website is a voluntary contribution toward TripThrd. It is paid through Razorpay. It is not a purchase of a trip, a booking, or a stored balance.',
      ],
    ),
    LegalSection(
      title: 'TripThrd’s own material',
      paragraphs: [
        'The TripThrd name, logo, and the app itself belong to TripThrd. You may use them only to use the product. Do not copy the app or present it as your own.',
      ],
    ),
    LegalSection(
      title: 'Other services',
      paragraphs: [
        'Maps, photo storage, Google sign-in, email, and chip-in payments use other companies. Their terms also apply when you use those features. A shop, airline, or hotel you mention in a trip is not part of TripThrd.',
      ],
    ),
    LegalSection(
      title: 'Ending use',
      paragraphs: [
        'You may delete your account at any time from Settings, once every trip balance for you is zero. TripThrd may suspend or close an account that abuses the product or other people.',
      ],
    ),
    LegalSection(
      title: 'The product as it is',
      paragraphs: [
        'TripThrd is provided as it is. Trips, messages, and ledgers depend on the people using them and on networks outside TripThrd. To the extent the law allows, TripThrd is not liable for a trip that changes, a message someone else sends, or a payment made outside the app.',
      ],
    ),
    LegalSection(
      title: 'These rules',
      paragraphs: [
        'How data is kept is described in the Privacy note. These rules are governed by the laws of India.',
        'The date at the top is the version you are reading. Continuing to use TripThrd after a change means you accept the new version. Questions can go through the Support page at tripthrd.com/support.',
      ],
    ),
  ],
);

LegalDocument? legalDocumentById(String id) {
  switch (id) {
    case 'privacy':
      return privacyDocument;
    case 'terms':
      return termsDocument;
    default:
      return null;
  }
}
