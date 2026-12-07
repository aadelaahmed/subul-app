---
name: flutter-ui-qa
description: Run and extend the subul-app (Flutter) analyzer and widget tests for a QA cycle. Use when fixing or verifying app tasks from the audit (../subul-backend/docs/qa-contract-audit.md), testing a screen's loading/empty/error/populated states, form and server field errors, snackbars, or layout on small screens, large text and with the keyboard open.
---

# Flutter UI QA (subul-app)

Source of truth: `../subul-backend/docs/qa-contract-audit.md`. Its section 1 lists every screen, its role, its states and its endpoints.

## Rules

- Do not change application logic unless the task asks for it, or a test command cannot run without it. Tests and `test/helpers.dart` are fine.
- Never weaken an assertion, skip a test, or swallow errors (no `FlutterError.onError` overrides) to get green.
- Any test that changes `tester.view` (size, pixel ratio, insets, padding) **must** restore it with `addTearDown`. `useViewport()` does this; if you set `tester.view.*` by hand, call `addTearDown(tester.view.reset)` first.
- Report with the template at the end, every time.

## 1. Run the checks

Flutter lives in `~/.subul-tools/sdk/flutter` (not on PATH).

**Full check (preferred, Windows):** from `subul-app`:

```bash
cmd //c flutter-check.bat
```

It runs `flutter create .` (keeps existing files), then `pub get`, `analyze` and `test`, and writes:

- `flutter-check.log`: steps, with `analyze exit 0` and `test exit 0`.
- `flutter-analyze.log`: must end `No issues found!`.
- `flutter-test.log`: must end `All tests passed!`; the last `+N` is the test count.

The analyze and test logs are UTF-16. Read them with:

```bash
iconv -f utf-16 -t utf-8 flutter-analyze.log
```

or with `tail`, after stripping NULs: `tr -d '\0' < flutter-test.log | tail`.

**Faster loop:**

```bash
FLUTTER="$HOME/.subul-tools/sdk/flutter/bin/flutter"
"$FLUTTER" analyze
"$FLUTTER" test test/widget_test.dart --plain-name "suggest form"
"$FLUTTER" test test/layout_test.dart
```

Infos count as issues: `analyze` must report none. Finish every cycle with the full check. Don't commit files that `flutter create` regenerates unless the task is about them.

## 2. Test tools (`test/helpers.dart`)

- **`wrap(child, backend:, session:, google:, textScale:)`**: the app's scope, theme and Arabic (RTL) locale around one screen. `textScale` simulates the phone's font size.
- **`FakeBackend()..on('GET /api/v1/babs', body, status: 200)`**: answers by `METHOD /path` and records every request in `backend.requests`. An unmocked route answers 404 problem+json.
- **JSON builders:** `babJson(...)`, `clipJson(...)`.
- **Sessions:** `signedInSession(admin: true)`.
- **`reveal(tester, finder)`**: scrolls lazily built lists until the widget exists. Use it instead of `ensureVisible` for anything below the fold.
- **`viewports`:**
  - small phone 320x568
  - phone 360x640
  - large phone 412x915
  - tablet 800x1280
  - landscape 1024x600
- **`useViewport(tester, size, keyboard: 300)`**: sets the size and an optional keyboard inset, and resets them in teardown.
- **Server error bodies:** problem+json, e.g. `{'status': 400, 'detail': '...', 'errors': {'url': '...'}}` with `status: 400`.

## 3. What to check

### a. The four states, for every screen touched

| State | How |
|---|---|
| Loading | `pumpWidget` then a single `pump()` (no settle): expect `LoadingView` or the spinner. Then `pumpAndSettle()`. |
| Empty | `on(route, [])` or an empty page `{'items': [], 'nextCursor': null}`: expect the `EmptyView` message. |
| Error | `on(route, {'status': 500, 'detail': 'x'}, status: 500)`: expect `ErrorView` with Arabic text from `errorMessage`. Tap retry and assert a second request in `backend.requests`. Also cover 401 (signed out), 403 (admin only) and network failure where relevant. |
| Populated | Realistic Arabic data, including long names and descriptions and null optional fields: expect the content, and for paged lists the next page via `reveal`. |

### b. Forms and errors

- **Client validation:** a bad input shows its message and sends **no** request. Assert `backend.requests.where((r) => r.method == 'POST')` is empty.
- **Server field errors:** a 400 with `errors: {field: ...}` shows `fieldMessage(field)` **under that field** for fields the form has: suggest uses `url`, `audioUrl`, `babId`, `reason`, `startSec`, `endSec`; the clip editor uses `url`, `audioUrl`, `title`, `summary`, `startSec`, `endSec`.
- **Fields with no input** (e.g. `babIds`, `sourceId`, `existingClipId`) or with no Arabic text must still reach the user in a **snackbar** (`unshownFieldError`).
- **A non-400** shows `errorMessage(e)` in a snackbar. Nothing may fail silently.
- **A new field key** from the backend gets Arabic text in `lib/common/messages.dart` and a test.
- **Success:** the snackbar text shows, and the screen pops when that is the flow.

### c. Layout: no overflow anywhere

For each screen touched, at minimum:

- small phone and landscape at `textScale: 1.0` and `2.0`
- forms on the small phone with `keyboard: 300` and `textScale: 1.3`
- wide layouts (e.g. the admin dashboard at ≥ 900 wide) at landscape and tablet

After `pumpAndSettle()`, assert `expect(tester.takeException(), isNull);`. "A RenderFlex overflowed" is an exception and must fail the test. Then scroll to the primary action (`reveal`) and assert again. `test/layout_test.dart` is the template.

Watch RTL: icons, `EdgeInsetsDirectional`, and LTR text (links, times) staying `TextDirection.ltr`.

## Report template

```
## Flutter UI QA: <task / audit IDs>
Result: PASS | FAIL
Analyze: <No issues | n issues (list)>
Tests: <N> run, <f> failed (from flutter-test.log)
Failures:
- <file: test name>: <1-line error>. Root cause: <file:line + why>. Fix: <done / proposed>
Coverage: states [screen: L/E/∅/P] · forms [..] · snackbars [..] · layout [viewports × text scale × keyboard]
Files modified:
- <path>: <what and why> (app logic? yes/no)
Open issues / not covered:
- ...
```
