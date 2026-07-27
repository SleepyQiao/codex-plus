# FollowCodex

Flutter macOS toolbar that follows the ChatGPT window from the outside edge.

## Behavior

- 50 px wide floating toolbar.
- 5 px gap from the right edge of the ChatGPT window.
- 10 px toolbar corner radius.
- Height adapts to the number of tools.
- Personal and Company are mutually exclusive selected modes.
- Hosts is an independent toggle.
- Icons are drawn in a Lucide-style 24 px line icon language.

## Build

Install Flutter with Windows desktop support, then run:

```powershell
flutter pub get
flutter test
flutter build windows
```

The Windows manifest requests administrator privileges so the Hosts toggle can edit:

```text
C:\Windows\System32\drivers\etc\hosts
```

## Notes

The local machine used for this scaffold did not have `flutter` or `dart` on PATH, so build verification must be run after installing Flutter SDK.
