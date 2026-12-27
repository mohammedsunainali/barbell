// Which product this bundle is.
//
// LOCAL_ONLY is the consumer iPhone app (`npm run build:ios`, VITE_LOCAL_ONLY=1): no account, no
// server, no pairing, no provider keys and no network at all — first launch works in airplane
// mode. Everything that talks to a server stays in the source for the self-hosted web app and the
// Android build; here it is unreachable three times over:
//   1. the flag is replaced at build time, so the screens are not in the bundle's routes
//   2. lib/api.js refuses to make a request
//   3. vite.config.js puts a Content-Security-Policy in index.html with no network origin in it
export const LOCAL_ONLY = import.meta.env.VITE_LOCAL_ONLY === '1'
