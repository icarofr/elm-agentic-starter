/**
 * The framework's client entry point, and the two values it must supply.
 *
 * **This file is load-bearing, not boilerplate.** `elm-pages`' own client bundle
 * does `import userInit from "/index"`, so deleting it fails the build with
 * `Rollup failed to resolve import "/index"` — which is exactly how gate check 7
 * caught the first attempt to remove it. It is the one JavaScript file the
 * substrate genuinely needs, and the only one it keeps.
 *
 * ## What it does, and deliberately does not do
 *
 * The starter version did two things this repo cannot allow:
 *
 * 1. `console.log("App loaded", app)` — a debug statement left in the shipped
 *    bundle. Silent in production, noisy in development, and a pattern an agent
 *    copies into every file it touches.
 * 2. `flags: () => "You can decode this in Shared.elm using Json.Decode.string!"`
 *    — a **string** flag, which exists only to demonstrate decoding. This app
 *    has no user flags (`Shared.Data` is `()`), so the honest value is `null`:
 *    there is nothing to decode, and inventing a payload would be a value no
 *    Elm code reads.
 *
 * `load` is kept because the framework calls it with the initialised Elm app;
 * there is nothing for the substrate to do there yet, and an empty async
 * function documents that fact better than an invented side effect.
 *
 * If this repo ever needs browser-side setup — a port, a service worker, a
 * view transition — it belongs here, in one file, with the same rule as
 * everything else: it must earn its place against the gates.
 */

const config = {
    /**
     * Called once with the initialised `Elm.Main` app. Reserved for real
     * browser-side setup; intentionally empty.
     *
     * @param {Promise<unknown>} elmLoaded
     */
    load: async function (elmLoaded) {
        await elmLoaded;
    },

    /**
     * Elm's `flags`. `Shared.Data` is `()`, so there are no user flags, and
     * `null` is the value that decodes to nothing rather than a placeholder
     * string pretending to be one.
     */
    flags: function () {
        return null;
    },
};

export default config;
