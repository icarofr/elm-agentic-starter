import { defineConfig } from "vite";
import adapter from "elm-pages/adapter/netlify.js";

export default {
  vite: defineConfig({}),
  adapter,
  headTagsTemplate(context) {
    // **No stylesheet, deliberately.**
    //
    // The starter emitted `<link rel="stylesheet" href="/style.css" />` and
    // shipped a hand-written `style.css` whose only rule set the body font —
    // a value `Design.Tokens.layout` already sets through elm-ui's typed
    // `Font.family`. Two sources of truth for one decision, and the raw one sat
    // outside every rule because it is not Elm.
    //
    // A CSS file here is a hole in the repo's central claim. Nothing in Elm
    // needs one: elm-ui generates the stylesheet from typed attributes, and
    // gate check 11 fails the build if a `.css` file reappears.
    return `
<meta name="generator" content="elm-pages v${context.cliVersion}" />
`;
  },
  preloadTagForFile(file) {
    // add preload directives for JS assets and font assets, etc., skip for CSS files
    // this function will be called with each file that is processed by Vite, including any files in your headTagsTemplate in your config
    return !file.endsWith(".css");
  },
};
