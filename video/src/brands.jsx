// Crisp brand marks as single SVGs, so they scale cleanly and line up with text.
// WhatsApp glyph: simple-icons (CC0). Spreadsheet and UPI marks are simple drawings.

const WA_PATH =
  "M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.15-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.298-.347.446-.52.149-.174.198-.298.298-.497.099-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 01-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 01-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 012.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0012.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 005.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893a11.821 11.821 0 00-3.48-8.413Z";
export const WA_GREEN = "#25D366";

// Text sits on the baseline and its capitals are about 0.7em tall, so an icon of height h
// (in em) is centred on the capitals when its bottom sits (0.35 - h/2)em above the baseline.
export const capAlign = (h) => `${(0.35 - h / 2).toFixed(3)}em`;

// WhatsApp. "app": white glyph on a green rounded tile; "badge": on a green circle;
// "glyph": just the green glyph.
export function WhatsAppMark({ size = 40, variant = "app", style }) {
  if (variant === "glyph") {
    return (
      <svg viewBox="0 0 24 24" width={size} height={size} style={style} aria-label="WhatsApp">
        <path d={WA_PATH} fill={WA_GREEN} />
      </svg>
    );
  }
  const round = variant === "badge" ? 50 : 24;
  return (
    <svg viewBox="0 0 100 100" width={size} height={size} style={style} aria-label="WhatsApp">
      <defs>
        <linearGradient id="wa-bg" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#5BEA82" />
          <stop offset="1" stopColor="#1EBE57" />
        </linearGradient>
      </defs>
      <rect width="100" height="100" rx={round} fill="url(#wa-bg)" />
      <svg x="20" y="20" width="60" height="60" viewBox="0 0 24 24">
        <path d={WA_PATH} fill="#fff" />
      </svg>
    </svg>
  );
}

// A spreadsheet app tile: green, a white grid sheet behind, an "X" panel in front.
export function SheetMark({ size = 40, style }) {
  return (
    <svg viewBox="0 0 100 100" width={size} height={size} style={style} aria-label="Spreadsheet">
      <rect x="30" y="10" width="62" height="80" rx="10" fill="#fff" />
      <path d="M30 37h62M30 63h62M61 10v80" stroke="#21A366" strokeWidth="3" />
      <rect x="8" y="24" width="52" height="52" rx="9" fill="#107C41" />
      <path d="M22 38l24 24M46 38L22 62" stroke="#fff" strokeWidth="8" strokeLinecap="round" />
    </svg>
  );
}

// UPI: the letters with the green and orange arrows.
export function UpiMark({ height = 22, style }) {
  return (
    <svg viewBox="0 0 64 24" height={height} width={(height * 64) / 24} style={style} aria-label="UPI">
      <text x="0" y="20" fontFamily="Montserrat, sans-serif" fontWeight="900" fontStyle="italic" fontSize="21" fill="#4B4F54" letterSpacing="-0.5">
        UPI
      </text>
      <path d="M48 3l9 9-9 9z" fill="#097939" />
      <path d="M54 3l9 9-9 9z" fill="#ED752E" />
    </svg>
  );
}
