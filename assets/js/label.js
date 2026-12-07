const setIdeaLabelBackgroundColor = (el) => {
  const color = el.getAttribute("data-color");
  el.style.backgroundColor = color;
}

const LABEL_COLOR_FORMAT = /^#[0-9a-f]{6}$/i

// Colors the idea card in its label colors: the label color for one label,
// a diagonal gradient across all label colors for several labels.
// The value is set as a CSS custom property (used by `.IdeaCard--labeled`) via the DOM,
// because the content security policy does not allow inline style attributes.
const setIdeaCardLabelBackground = (el) => {
  const colors = (el.getAttribute("data-label-colors") || "")
    .split(",")
    .map((color) => color.trim())
    .filter((color) => LABEL_COLOR_FORMAT.test(color))

  if (colors.length === 0) {
    el.style.removeProperty("--idea-card-bg")
  } else if (colors.length === 1) {
    el.style.setProperty("--idea-card-bg", colors[0])
  } else {
    el.style.setProperty("--idea-card-bg", `linear-gradient(135deg, ${colors.join(", ")})`)
  }
}

export { setIdeaLabelBackgroundColor, setIdeaCardLabelBackground }
