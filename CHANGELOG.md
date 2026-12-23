# Blue Triangle 3.16.2, Latest
### New Features & Improvements
- Added purchase confirmation de-duplication so a repeated order (same order number within ±1 hour in a session) is not counted as revenue twice.
- Added `onConfigurationChanged` so the React Native SDK uses the same remote config and sampling decisions as the native SDK.
- Added `reportJSHang(durationMs:)` so React Native JS-thread hangs are included in the screen's responsiveness grade.
- Added `setLogListener(_:)` so native SDK logs can be shown in the React Native terminal.
- Added `symbolType` to MetricKit stack traces so crashes are symbolicated correctly.
- MetricKit hang, slow launch, excessive CPU and disk write reports now send the same JSON stack trace as crashes.
- Fixed the ANR message so it reads clearly: "Potential ANR Detected. A task blocked the main thread for 5.0 seconds."
- Errors raised while no timer is running (ANR, memory warning, network error, crash) now send the last screen's name instead of the default page name. MetricKit reports from an earlier run send that run's last screen when it can be matched to the report's time window.
- A main-thread stall of exactly 750 ms now counts as a hang (previously only longer than 750 ms).
- Time spent outside the app (Notification Center, Control Center, a system alert, the app switcher) is no longer counted as a hang.
- App installs are now reported on the first launch with no saved app version, however long after the install it is. Existing users who update to the first app version that tracks installs are also counted once, so expect a one-time rise in installs.

# Blue Triangle 3.16.1, Dec 11 2026
### New Features & Improvements
- Fixed a possible NSMallocException crash when recording breadcrumbs.

# Blue Triangle 3.16.0, Nov 3 2026
### New Features & Improvements
- Added MetricKit integration to capture and report crash, hang, CPU, disk write, and slow launch diagnostics.
- Improved crash and error reporting with structured stack traces for MetricKit crashes and diagnostics.
- Added UI responsiveness monitoring with screen-level hitch and hang tracking.
- Added NetworkErrorWatchDog to capture and report network errors with detailed metadata.
- Added fatal and non-fatal error sample rates, decided per session and configurable from remote config.
- Improved SwiftUI screen grouping with automatic screen group name updates during view navigation.
- Added screenCount, httpMethod, sdkVersion, and sdkId to the Native App payload
- Fixed incorrect nst (navigation start time) in error payloads
- Fixed host and domain extraction for network requests captured by CustomNetworkTracker.

# Blue Triangle 3.15.14, July 27 2026
### Improvements
- Combined repetitive SwiftUI view entries in breadcrumbs for cases like list and for each. Multiple view appear in a list will be shown as a single entry with a count.

# Blue Triangle 3.15.13,  July 8 2026
### New Features and Bug Fixes
- Added .bttTrack modifier for auto instrumentor tracking
- Added NavigationStackTracker for NavigationStack path tracking
- Fixed multiple group creation for the same screen during scrolling
- Fixed impact on screen name resolution caused by repeated child views

# Blue Triangle 3.15.12, May 22 2026
### New Features and Bug Fixes
- App installs tracking: BlueTriangle can now track new app installs.
- App Force Restart Tracking: If the user force restarts the app, kills it, and restarts immediately, BlueTriangle tracks it as Force Restart. User has a tendency to force restart the app if something on the current screen is not working. BlueTriangle can now track this as an error.

### Bug Fixes and Improvements
- Disabling user tap interspersion for groups will also disable it in breadcrumbs.

# Blue Triangle 3.15.11, Apr 30 2026
### Bug Fixes and Improvements
- Fixed an occasional concurrency crash while updating session Id.

# Blue Triangle 3.15.10, Mar 23 2026
### Bug Fixes and Improvements
- Added breadcrumbs for ANRs, crashes, and memory warnings
- Added configKey to launch beacon
- Fixed the issue causing long PGTM to LauchTime.

# Blue Triangle 3.15.9, Feb 18 2026
### Improvements
- Added support for auto checkout reporting via remote configuration.
- Added eventID to the NATIVEAPP property for all event types.
- Added support for custom categories and additional parameters abTestID, campaignMedium, campaignName, campaignSource, and dataCenter.
- Added support and compatibility for Xcode 26.

# Blue Triangle 3.15.8, Jan 28 2026
### Bug Fixes and Improvements
- Removed Redundant HITS from errors
- Unifying the sample rates for network and classes
- WCD flag to denote whether the session has WCD data
- Matching pageType/Traffic segment between error and HITS beacons 

# Blue Triangle 3.15.7, Dec 22 2025
### Bug Fixes and Improvements
- Added the ability to enable or disable SDK features through remote configuration, including CrashTracking, ANRTracking, MemoryWarning, LaunchTime, WebViewStitching, NetworkStateTracking, and GroupingTapDetection.
- Fixed a crash that occurred while reporting a signal crash when calling setCurrentPageName.
- Fixed issues related to launch time reporting and pgtm.

# Blue Triangle 3.15.6, Nov 24 2025
### Bug Fixes and Improvements
- Added swift 6 strict concurancy compatiblity by adding preconcurancy and unchacke sendable.

# Blue Triangle 3.15.5, Nov 21 2025
### Bug Fixes and Improvements
- Lowercased entry type value to lowercased "screen"
- Changed remote config URL to use site ID prefix
- Fixed network sample rate config parsing to accept decimal values e.g. 1.5%, 2.5%, etc.

# Blue Triangle 3.15.4, Nov 19 2025
### Bug Fixes and Improvements
- Fixed an occasional concurrency crash when a timer ended by calling end method.
- Fixed a rare race condition that happens during very quick background foreground action.

# Blue Triangle 3.15.3, Nov 4 2025
### Bug Fixes and Improvements
- Fixed an occasional concurrency crash when updating child sample rate.
- Fixed a rare concurrency crash occurs during ANR reporting.

# Blue Triangle 3.15.2, Oct 9 2025
### Bug Fixes and Improvements
- Occasional crash fix while switching network from Wi-Fi to cellular and vice versa.

# Blue Triangle 3.15.1, Sept 16 2025
### New Features
- Added CPU, Memory performance detail to group child view

# Blue Triangle 3.15.0, Sept 2 2025
### New Features
- Automated Grouping of all single-screen Views/Controllers.
- Automated group name through screen title or class name.
- Manual API to start a new group with setNewGroup(<Group name>).
- Manual API to provide group name with setGroupName(<Group name>) method.
- Added the ability to remotely enable or disable grouping through the remote configuration system, allowing dynamic control over this feature in real-time for tracking both SwiftUI and UIKit views. It is enabled by default.
- Calculation of page time for Group by doing a sum of all group controllers/views with discarding overlapped timings.
- Sending groupingCause field in NativeApp (timeout, tap, manual)
- Entry type sent as “screen” for controllers/views in WCD.

# Blue Triangle 3.14.2, Aug 1 2025
### New Features
 - Added the ability to remotely enable or disable screen tracking through the remote configuration system, allowing dynamic control over this feature in real-time for tracking both SwiftUI and UIKit views.
 - Improved sdkVersion and appVersion reporting.
 - Include confidenceRate and confidenceMsg to show the trust level in pgTM.
 - Update the remote configuration URL to include siteID, os, app, and osVersion parameters. This will enable to apply configuration for selective audiences.

# Blue Triangle 3.14.1, Jun 6 2025
### Bug Fixes and Improvements
  - Added custom varriable to exclude 20 payload
  - Added "ScreenTracker" as the value for TrafficSegment and PageType to automatic timer.
  
# Blue Triangle 3.14.0, April 8 2025
### New Features
  - Added support for Blutriange and Microsoft clarity session mapping. Added ability to detect clarity sdk present in host app, if present associate clarity session url with timers

# Blue Triangle 3.13.2, Feb 7 2025
### New Features
  - Added ability to disabling or enabling the SDK through the remote configuration system, providing full control over its functionality in real-time. When the SDK is disabled, all features, including data collection, processing, and network operations, are suspended.
### Bug Fixes and Improvements
- Resolved an issue in the CaptureTimerManagerTests where asynchronous handler execution would sometimes occur after the test timeout.

# Blue Triangle 3.13.1, Dec 27 2024
### New Features
- Ability to remotely ignore automatically tracked screen names. Developers can configure a list of page names from the BlueTriangle portal, which will be ignored from tracking. Any view controller class name or page name given in SwiftUI .bttTrackScreen() modifiers will also be ignored. These names are case-sensitive. This feature allows developers to remotely calibrate the list of view controllers or views they want to track at any time.
  
### Bug Fixes and Improvements
- Ignore system-defined view controllers whose bundleIdentifier starts with com.apple
- Fixed an issue where non-ASCII characters in the User-Agent header were not properly encoded, leading to server-side decoding errors. Non-ASCII characters are now replaced with ? to ensure compatibility and prevent errors during processing.

# Blue Triangle 3.13.0, Dec 6 2024
### New Features
-  Ability to remotely overwrite Network Sample Rate.
-  Improved way to test SDK integration using xcode scheme launch arguments for testing full Network Sample Rate in xcode debug sessions.
-  Deprecated customCategories, customNumbers and customVariables Page class of BTTimer. Use BlueTriangle 'setCustomVariables(_ variables : [:] )' methods instead.

# Blue Triangle 3.12.0, Oct 23 2024
### New Features
- Added support for Custom Variables

# Blue Triangle 3.11.0, Oct 7 2024
### New Features
-  Adding support for collecting Cellular Network Type

# Blue Triangle 3.10.1, Sep 23 2024
### New Features
-  Adding support for collecting iOS Device Model

# Blue Triangle 3.10.0, Sep 4 2024
### New Features
-  Added session expiry after 30 minutes of inactivity
-  Session will now be maintained within 30 minutes duration across app background, app kills and system reboots
-  Automatically updates session in WebView on session expiry

# Blue Triangle 3.9.2, AUG 9 2024
### Bug Fixes and Improvements
- Removed Device Name from pageType field from the error request payloads

# Blue Triangle 3.9.1, JUL 26 2024
### New Features
- Added the verifySessionStitchingOnWebView function to troubleshoot Session Stitching with WKWebView
### Bug Fixes and Improvements
- Fixed an issue with Traffic Segment default value in Automatic Tracker timers
- Fixed an issue with the Memory Warning message

#Blue Triangle 3.9.0, JUL 12 2024
### New Features
- Introduced Signal Crash tracking alongside the existing crash support.

# Blue Triangle 3.8.0, JUN 17 2024
### New Features
- Added the Cart Count and Cart Count Checkout fields to the PurchaseConfirmation


# Blue Triangle 3.7.1, JUN 10 2024
### Bug Fixes and Improvements
- Fixed Xcode 15.3 SDK build issue

# Blue Triangle 3.7.0, MAY 22 2024
### New Features
- Automatic Hot and Cold Launch Time Tracking
### Bug Fixes and Improvements
- Fixed an issue with WebView not capturing network requests if Screen Tracking disabled


# Blue Triangle 3.6.0, MAY 2 2024
### New Features
- SDK can now be configured with only the Site ID, with all stat tracking enabled by default
- Added convenient function for manual network tracking with URLRequest and URLResponse
### Bug Fixes and Improvements
- Fixed bug related to disabling Network State

# Blue Triangle 3.5.1, APR 26 2024
### New Features
- Added Privacy Manifest

# Blue Triangle 3.5.0, MAR 20 2024
### New Features
- Network state capture
- WebView tracking
- Memory Warning
### Bug Fixes and Improvements
- Improved CPU and Memory Tracking feature
- Improved offline caching mechanism with the inclusion of Memory limit and Expiration.
- Added support for capturing Network Errors

# Blue Triangle : 3.4.1, SEP 21 2023
### Bug Fixes and Improvements
- Fixed edge case where Screen Tracking performance time reported incorrectly for SwiftUI views.

# Blue Triangle : 3.4.0, JUL 24 2023
### New Features
- Automated Screen View Tracking for view controllers and SwiftUI views
- Application Not Responding tracking and reporting as 'ANRWarnings'
- All crashes and ANRWarnings now correctly report the screen where the error occurs
