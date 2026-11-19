/// Address of your Cloudflare Worker. It is built into the app so that users
/// can use AI analysis and the online library right away, without typing
/// anything. Anyone can still override it in Settings -> Advanced.
///
/// NOTE: anything inside an app can be extracted by someone who unpacks it, so
/// this address is not a secret. The Worker therefore rate-limits requests and
/// never exposes your Gemini key.
const kDefaultServer = 'https://slide-ai.yyypoe41.workers.dev';

/// Leave empty if the Worker has NO `APP_TOKEN` secret (recommended for the
/// no-setup experience). If you keep `APP_TOKEN` on the Worker, put the same
/// value here so the app can send it; it only deters casual scanners.
const kDefaultAiToken = '';
