# Quick Look preview extension (not shipped yet)

The `MahjTallyPreview` target and its code (`MahjTallyPreview/`, `Shared/PreviewCard.swift`,
`Shared/BookPreview.swift`) are in the project, but the app does not depend on or embed it, so
archives and TestFlight builds are the same as before.

Xcode Cloud's export step fails when the app contains the extension, because the extension's bundle
ID `com.mahjtally.app.preview` has no App ID or provisioning profile ("No account", exit code 70).

## To turn it on

1. In the Apple Developer portal, register the App ID `com.mahjtally.app.preview`
   (Certificates, Identifiers & Profiles, Identifiers, +, App IDs, App Extension).
   With automatic signing the profile is then made for you.
2. In Xcode, select the MahjongCompanion target, General, "Frameworks, Libraries, and Embedded
   Content", and add `MahjTallyPreview.appex` with "Embed Without Signing" changed to "Embed & Sign"
   (or restore the script phase below), and add `MahjTallyPreview` under Build Phases, Target Dependencies.
3. Archive and check that Export works before sending it to TestFlight.

## The script phase that was used for embedding (on the app target, after "resources")

```
        {
          "kind": "script",
          "name": "Embed Quick Look extension",
          "shell": "/bin/sh",
          "script": [
            "set -e",
            "SRC=\"$BUILT_PRODUCTS_DIR/MahjTallyPreview.appex\"",
            "DST=\"$TARGET_BUILD_DIR/$PLUGINS_FOLDER_PATH\"",
            "mkdir -p \"$DST\"",
            "rm -rf \"$DST/MahjTallyPreview.appex\"",
            "# The extension is already signed by its own target, and a copy keeps that signature.",
            "# It is not signed again here: Xcode Cloud has no signing identity in this script's keychain.",
            "/usr/bin/ditto \"$SRC\" \"$DST/MahjTallyPreview.appex\"",
          ],
        },
```

It also needs `"dependencies": [ "MahjTallyPreview" ]` on the app target and
`"ENABLE_USER_SCRIPT_SANDBOXING": "NO"` in the app target's build settings.
