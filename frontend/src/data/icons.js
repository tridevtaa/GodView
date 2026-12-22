// Godview's own icons, made in the icon studio (studio/, prompts in
// studio/prompts.js) and saved to public/icons/godview/<name>.webp.
export const picUrl = (name) => `/icons/godview/${name}.webp`;

// Top bar sections
export const SECTION_PIC = {
  home: "house",
  students: "student",
  academics: "open-book",
  planner: "calendar",
  fees: "rupee",
  requests: "paper-plane",
  employees: "teacher",
  transport: "school-bus",
};

// More menu (phones): each screen's picture
export const SCREEN_PIC = {
  admissions: "admission",
  certificates: "certificate",
  attendance: "attendance",
  homework: "books",
  syllabus: "syllabus",
  marks: "results",
  calendar: "calendar",
  datesheet: "datesheet",
  timetable: "timetable",
  notices: "loudspeaker",
  employees: "teacher",
  "staff-attendance": "staff-checkin",
  "org-chart": "org-chart",
  access: "key",
  transport: "school-bus",
};

// Student profile: section tabs and action buttons
export const PROFILE_TAB_PIC = { details: "id-card", fees: "rupee", messages: "speech-balloon", results: "results", certificates: "certificate" };
export const ACTION_PIC = { message: "speech-balloon", call: "telephone", edit: "pencil", delete: "trash-bin" };
