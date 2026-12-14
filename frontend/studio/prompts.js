// Prompts for Google Flow, one per icon. Names match the files the app
// uses (src/data/icons.js). The studio saves each finished icon to
// public/icons/godview/<name>.webp.

// Icons saved before this were made from older prompts (all in Godview blue);
// the studio marks them to make again.
export const PROMPTS_UPDATED = Date.parse("2026-12-14T12:03:00Z");

// Backgrounds the studio takes out. White suits most objects; white or cream
// objects go on magenta so their edges don't melt into the background.
const BG = {
  white: "a perfectly flat, solid pure white background (#FFFFFF)",
  magenta: "a perfectly flat, solid bright magenta background (#FF00FF), with no magenta light or reflection on the object",
};

// The look, shared by every prompt. palette: the object's own colours.
export const STYLES = {
  smooth: {
    label: "Smooth 3D",
    hint: "Polished and minimal, each object in its own natural colours",
    text: ({ palette, symbols, bg = "white" }) =>
      [
        "Minimal 3D app icon, polished and premium: one bold, simple silhouette with very few details, smooth satin surfaces with soft subtle gradients, gently rounded edges, soft even light from the top left.",
        "Clean and modern, like a high-end app icon set. Not clay, not plasticine, not a toy: no texture, no fingerprints, no tiny decorations.",
        `Colours: ${palette}. Natural, true-to-life colours, slightly soft and warm so the whole set feels consistent.`,
        symbols ? "No words or letters other than the symbol described." : "No text, letters or numbers.",
        "One object only, centred, straight front view with a slight tilt, filling about 80% of the frame.",
        `Isolated on ${BG[bg]}: no floor, no cast shadow, no reflection, no vignette, no border.`,
        "Square 1:1 image.",
      ].join(" "),
  },
  flat: {
    label: "Flat",
    hint: "Clean flat shapes, crisp at small sizes",
    text: ({ palette, symbols, bg = "white" }) =>
      [
        "Flat vector app icon: one bold, simple silhouette made of a few geometric shapes with generous rounded corners, flat natural colours, no outlines, no gradients, no shadows, no texture, no tiny details.",
        `Colours: ${palette}.`,
        symbols ? "No words or letters other than the symbol described." : "No text, letters or numbers.",
        "One object only, centred, straight front view, filling about 80% of the frame.",
        `Isolated on ${BG[bg]}, no border.`,
        "Square 1:1 image.",
      ].join(" "),
  },
};

// group: where it shows. used: every place in the app that uses it.
// bg: "magenta" for white or cream objects.
export const ICONS = [
  // Student profile: Edit and Delete (its other icons are shared, below)
  { group: "Student profile", name: "pencil", used: "Profile: Edit", subject: "A pencil tilted diagonally, its point down to the lower left", palette: "a yellow pencil with a natural wood tip, a graphite point and a pink eraser in a silver band" },
  { group: "Student profile", name: "trash-bin", used: "Profile: Delete", subject: "A rounded trash bin with its lid on", palette: "glossy red with a slightly darker red lid" },

  // More menu (phones), in the menu's order
  { group: "More menu", name: "admission", used: "More: Admissions", subject: "A clipboard holding an application form, with a small round person badge and a plus sign in one corner", palette: "a warm brown wooden clipboard with a silver clip, a white form with soft grey lines, a small green plus badge" },
  { group: "More menu", name: "certificate", used: "More: Certificates · Profile: Certificates tab", subject: "A certificate sheet with two short lines and a round award seal with two ribbon tails in the lower corner", palette: "cream parchment with a thin gold border, a gold seal with red ribbon tails", bg: "magenta" },
  { group: "More menu", name: "attendance", used: "More: Attendance", subject: "A clipboard with a short checklist of three rows, each with a tick", palette: "a warm brown wooden clipboard with a silver clip, white paper, green ticks" },
  { group: "More menu", name: "books", used: "More: Homework · Home: homework · Profile: stream", subject: "A short stack of three closed books, the top one slightly turned", palette: "covers in classic red, green and blue, cream page edges" },
  { group: "More menu", name: "syllabus", used: "More: Syllabus", subject: "A spiral-bound notebook with a few short lines and a bookmark ribbon", palette: "a mustard yellow cover, silver spiral binding, a red ribbon" },
  { group: "More menu", name: "results", used: "More: Results · Profile: Results tab", subject: "A report card with a small rising bar chart and a star", palette: "a white card with bars in green, orange and blue and a gold star", bg: "magenta" },
  { group: "More menu", name: "calendar", used: "More: Calendar · Top bar: Planner · Home: events · Profile: dates", subject: "A desk calendar page with two binder rings on top and a neat grid of rounded date squares, one square highlighted", palette: "a white page with a red top band, silver rings, light grey dates and one red date", bg: "magenta" },
  { group: "More menu", name: "datesheet", used: "More: Datesheet", subject: "An exam paper with a few short lines and a small round alarm clock in one corner", palette: "a white paper with grey lines, an orange alarm clock", bg: "magenta" },
  { group: "More menu", name: "timetable", used: "More: Timetable", subject: "A small board with a neat grid of rounded blocks, a few of them filled in", palette: "a white board, blocks in soft green, yellow, pink and sky blue", bg: "magenta" },
  { group: "More menu", name: "loudspeaker", used: "More: Notices · Home: notices", subject: "A megaphone pointing to the right with two short curved sound lines in front of it", palette: "a bright red megaphone with a white rim and a dark grey handle, orange sound lines" },
  { group: "More menu", name: "teacher", used: "More: Staff · Top bar: Staff", subject: "A friendly faceless teacher, head and shoulders, with round glasses, beside a small chalkboard", palette: "natural warm skin, dark hair, a maroon cardigan, black glasses, a green chalkboard in a wooden frame with a white chalk line" },
  { group: "More menu", name: "staff-checkin", used: "More: Staff attendance", subject: "A round wall clock with a check mark badge at its lower right", palette: "a white clock face with black hands and a silver rim, a green check badge" },
  { group: "More menu", name: "org-chart", used: "More: Org chart", subject: "Three small rounded person badges joined in a tree: one on top, linked by lines to two below", palette: "badges in blue, green and orange, joined by grey lines" },
  { group: "More menu", name: "key", used: "More: App access", subject: "A key with a round head", palette: "polished brass gold" },
  { group: "More menu", name: "school-bus", used: "More: Transport · Top bar: Transport", subject: "A short rounded school bus, front three-quarter view", palette: "a classic yellow school bus with black trim, grey windows and black tyres" },

  // Top bar
  { group: "Top bar", name: "house", used: "Top bar: Home · Profile: home address", subject: "A simple house: a pitched roof with soft rounded corners and one arched door, nothing else", palette: "a terracotta red roof, cream walls, a brown wooden door" },
  { group: "Top bar", name: "student", used: "Top bar: Students", subject: "A friendly faceless student figure, head and shoulders only, wearing a graduation cap with a tassel", palette: "natural warm skin, dark hair, a black graduation cap with a gold tassel, a white shirt collar and a navy blazer" },
  { group: "Top bar", name: "open-book", used: "Top bar: Academics", subject: "An open book lying flat with gently curved pages and a ribbon bookmark", palette: "a dark red hardcover, cream pages, a gold ribbon", bg: "magenta" },
  { group: "Top bar", name: "rupee", used: "Top bar: Fees · Home: collect fee · Profile: Fees tab", subject: "A thick round coin embossed with the Indian rupee sign ₹", palette: "shiny gold", symbols: true },
  { group: "Top bar", name: "paper-plane", used: "Top bar: Inbox", subject: "A folded paper plane flying upward to the right", palette: "warm off-white cream paper with soft tan shading on the folds", bg: "magenta" },
  { group: "Top bar", name: "magnifier", used: "Tab bar: Search · Top bar: search", subject: "A magnifying glass, the handle down to the lower right", palette: "a polished silver rim, a dark wooden handle and pale sky blue glass with a soft white glint" },
  { group: "Top bar", name: "more-grid", used: "Tab bar: More", subject: "Four rounded square tiles in a neat two by two grid with small even gaps", palette: "tiles in terracotta, mustard yellow, sage green and sky blue" },

  // Home
  { group: "Home", name: "sun", used: "Home: good morning greeting", subject: "A round sun with short rounded rays", palette: "golden yellow with warm orange rays, no face" },
  { group: "Home", name: "backpack", used: "Home: students · Add student", subject: "A school backpack with a front pocket and two side straps", palette: "a red backpack with dark grey straps and yellow zip pulls" },
  { group: "Home", name: "speech-balloon", used: "Home: messages · Message parents · Profile: Messages", subject: "Two overlapping rounded speech bubbles, the front one larger", palette: "the front bubble in fresh green, the back one in sky blue" },
  { group: "Home", name: "telephone", used: "Home: new enquiry · Profile: Call", subject: "A classic rounded desk telephone with a curly cord", palette: "glossy red with a cream dial" },
  { group: "Home", name: "check-mark", used: "Home: attendance", subject: "A bold rounded check mark on a round badge", palette: "a green badge with a white check mark" },
  { group: "Home", name: "graduation-cap", used: "Home: results", subject: "A graduation cap (mortarboard) with a hanging tassel", palette: "black with a gold tassel" },
  { group: "Home", name: "memo", used: "Home: datesheet · any detail without its own picture", subject: "A notepad page with a few rounded lines and a pencil resting across it", palette: "a white notepad with grey lines, a yellow pencil", bg: "magenta" },

  // Profile details
  { group: "Profile details", name: "man", used: "Profile: father", subject: "A friendly faceless man, head and shoulders, short hair", palette: "natural warm skin, black hair, a light blue shirt" },
  { group: "Profile details", name: "woman", used: "Profile: mother", subject: "A friendly faceless woman, head and shoulders, hair tied back", palette: "natural warm skin, black hair, a maroon top" },
  { group: "Profile details", name: "mobile-phone", used: "Profile: phone numbers", subject: "A smartphone standing upright with a rounded screen", palette: "a black phone with a dark glossy screen and a subtle blue reflection" },
  { group: "Profile details", name: "email", used: "Profile: email", subject: "A closed envelope with its flap slightly raised and a small stamp", palette: "a white envelope with a red stamp", bg: "magenta" },
  { group: "Profile details", name: "cake", used: "Profile: date of birth", subject: "A small round birthday cake with one candle", palette: "chocolate brown sponge, cream frosting, a red candle with a yellow flame", bg: "magenta" },
  { group: "Profile details", name: "label", used: "Profile: category", subject: "A tag-shaped label with a round hole and a short string", palette: "kraft-paper tan with a brown string" },
  { group: "Profile details", name: "place-of-worship", used: "Profile: religion", subject: "A small Hindu temple (mandir): a stepped base, a pillared entrance and one tall curved shikhara spire with a small flag on top", palette: "carved sandstone in warm beige and stone tones, a golden kalash finial and a saffron flag" },
  { group: "Profile details", name: "id-card", used: "Profile: Aadhaar · student ID · Profile: Details tab", subject: "An ID card with a round photo placeholder and two short lines", palette: "a white card with a blue header band and a grey photo circle", bg: "magenta" },
  { group: "Profile details", name: "school", used: "Profile: admission type", subject: "A small school building with a round clock above the door and a little flag on the roof", palette: "red brick walls with white trim, a dark grey roof, a white clock, a brown door and a saffron flag" },
  { group: "Profile details", name: "flag", used: "Profile: house", subject: "A small flag waving on a short pole", palette: "a red flag on a silver pole" },
  { group: "Profile details", name: "door", used: "Profile: left on", subject: "A door standing slightly open with warm light coming through", palette: "a brown wooden door and frame with a brass handle, warm yellow light" },
];

export const GROUPS = [...new Set(ICONS.map((i) => i.group))];

export const promptFor = (icon, style) => `${icon.subject}. ${STYLES[style].text(icon)}`;
