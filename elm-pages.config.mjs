import { defineConfig } from "vite";
import adapter from "elm-pages/adapter/netlify.js";
import elmTailwind from "elm-tailwind-classes/vite";
import tailwindcss from "@tailwindcss/vite";

export default {
  /*
   * **`elmTailwind()` must come before `tailwindcss()`.**
   *
   * The first plugin writes `.elm-tailwind/styles.css` (a wrapper that tells
   * Tailwind which classes the Elm code actually uses) and generates the typed
   * Elm API. The second reads that wrapper. Reversed, Tailwind scans a project
   * with no safelist and the production build ships unstyled elements — a
   * failure that is invisible in dev, because the plugin writes blanket
   * `@source inline()` directives there for hot reload. Gate check 11b exists
   * precisely because only the *built* output can reveal it.
   */
  vite: defineConfig({
    plugins: [elmTailwind(), tailwindcss()],
  }),
  adapter,
  headTagsTemplate(context) {
    /**
     * **No stylesheet `<link>`, deliberately.**
     *
     * `app/style.css` is imported from `index.js` so Vite owns it: the build
     * fingerprints it, and in dev the HMR socket updates it. A `<link>` here
     * would be a second, untracked copy — and check 11 fails the build if one
     * appears, because a stylesheet loaded outside the bundler is a stylesheet
     * no gate can see.
     *
     * The inline script sets `data-theme` before first paint. It is inline
     * rather than in `index.js` because it must run *before* the bundle parses;
     * anything later paints the light palette first and flashes.
     */
    return `
<meta name="generator" content="elm-pages v${context.cliVersion}" />
<script>
  // Runs before first paint: no light flash for a dark-mode visitor.
  try {
    var stored = localStorage.getItem("theme");
    if (stored === "dark" || stored === "light") {
      document.documentElement.setAttribute("data-theme", stored);
    }
  } catch (e) {}
</script>
`;
  },
  preloadTagForFile(file) {
    // add preload directives for JS assets and font assets, etc, skip for CSS files
    // this function will be called with each file that's processed by Vite, including any files in your headTagsTemplate in your config
    return !file.endsWith(".css");
  },
};
