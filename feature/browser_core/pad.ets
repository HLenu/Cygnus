// SPDX-License-Identifier: MIT
// The tablet product only exposes services that work without system privileges.
export { IncognitoWebDataCleaner } from './src/main/ets/security/IncognitoWebDataCleaner'
export { FilterEngine, hostOf } from './src/main/ets/viapad/Filters'
export { UserScript, parseScript, isValidMatch, matchesUrl, exportScript, injectionCode } from './src/main/ets/viapad/UserScripts'
export { Profile, FilterList, SiteAgent, validAddress, navigationTarget, asAddress, validAgent,
  userAgent, readProfile, checkScript } from './src/main/ets/viapad/Profile'
export { PageMedia, MediaLink, hidingBatches, mediaProbe } from './src/main/ets/viapad/PageTools'
export { Suggestion, suggestions } from './src/main/ets/viapad/Suggestions'
