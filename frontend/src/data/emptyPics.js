import looks from "./emptyPics.json" with { type: "json" };

// How a card with nothing to show looks: words to match, its picture
// (public/icons/godview), the scene behind it (public/scenes) and the scene's
// tint. The first match wins. The app has the same list (empty_pics.dart).
const LOOKS = looks.map(([match, pic, scene, tint]) => ({ match: new RegExp(match), pic, scene, tint: `#${tint}` }));

export const emptyLook = (words) => LOOKS.find(({ match }) => match.test(words.toLowerCase()));

// The look of a picture we've already chosen, by its name.
export const lookOf = (pic) => LOOKS.find((l) => l.pic === pic) ?? LOOKS.at(-1);
