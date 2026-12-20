<p align="center">
  <img src="assets/nido.svg" alt="" width="76">
</p>

<h1 align="center">Nido</h1>

<p align="center">
  <img src="assets/onza.svg" alt="" width="18" align="middle">
  Built with <strong>Onza</strong>, a programming language created by <a href="https://github.com/bujosa">@bujosa</a>.
</p>

<p align="center">
  A local clipboard manager for macOS. Find recent clips in the menu bar,<br>
  save code snippets and organize your work by project.
</p>

<p align="center">
  <a href="#build">Build from source</a> ·
  <a href="#get-started">Get started</a> ·
  <a href="#link-previews">Link previews</a> ·
  <a href="#projects">Projects</a> ·
  <a href="#keyboard-shortcuts">Shortcuts</a> ·
  <a href="#data-and-privacy">Privacy</a>
</p>

> Nido 0.7.0 uses native macOS controls. The screenshots below show the previous 0.6.2 interface.

![Nido Library showing the Fieldnotes project, an Onza snippet and two related items](docs/images/library.png)

Press **⌘L** to switch between the Library and the compact menu. Your search, selected project and draft stay with you.

<p align="center">
  <img src="docs/images/history.png" width="32%" alt="History with a trash icon on every row and Delete revealed after a swipe">
  <img src="docs/images/projects.png" width="32%" alt="Project picker with Fieldnotes selected and a New project button">
  <img src="docs/images/editor.png" width="32%" alt="Snippet editor with a title, project, format and highlighted Onza code">
</p>

Nido requires macOS 14 or later. To [build from source](#build), use an Onza compiler that supports `--target appkit`.

## Get started

1. Click Nido in the menu bar. On first use, select **Enable history**. If capture is paused, choose **Resume**. If it says **Blocked**, allow clipboard access in System Settings.
2. Copy something with ⌘C or the Copy command in another app. A checkmark briefly appears in the menu bar. If you are browsing elsewhere in Nido, **New clip · Show history** takes you to the latest clip.
3. In the compact menu, click a row to copy it, then paste with ⌘V in the destination app. The eye opens a preview. The bookmark saves a clip under a title.
4. Use **Settings → History limit** to keep 10, 25, 50 or 100 clips. Nido asks before removing older clips when you lower the limit. **Clear history** leaves saved items and the Mac clipboard intact.

Automatic capture starts with the next copy after launch or resume. To import what is already on the clipboard, use **Add current clip** in Settings or in an empty history while capture is active.

## Link previews

Copy a single HTTP or HTTPS URL. The menu shows a native symbol and a short label. GitHub pull requests and issues display the repository and number. Try searching for `PR #42`, `issue` or part of the original address.

Click the eye or press Space on a focused menu row to preview a link. In Library, select the row. **Show URL** reveals the complete address, including query parameters and fragments. **Open in browser** opens the destination. **Copy** always preserves the original text.

![Nido showing a GitHub pull request and other links in Library](docs/images/links.png)

Nido builds cards locally from the address. GitHub, Figma, YouTube and Google Docs, Sheets and Slides have dedicated labels. Other sites use their domain and a readable path when available. Nido never fetches page titles, statuses, thumbnails or favicons. Saved links keep your custom title and project. Multi-line text, URLs with embedded credentials and links longer than 16 KiB stay as text.

## Write a note or snippet

Choose **+ New** or press ⌘N. In **Code**, new items start with the Onza format. Enter a title of up to 100 characters, choose an optional project, and select a format. The editor counts characters for text and lines for code. Shorter snippets show line numbers, with syntax highlighting for Onza. Images and file references keep their original content when you edit their title or project.

Press ⌘Return to save. Escape hides Nido and keeps your draft in memory while the app is running. Click the menu bar icon to resume editing. If you choose **Cancel** after changing an item, select **Keep editing** to continue or **Discard** to leave the editor. Switch between the compact and full layouts with ⌘L while editing. Nido follows the macOS Reduce Motion setting for interface animations.

## Browse and search

Choose **Library** or press ⌘L for a resizable window. Use the green macOS window button for full screen. Selecting a row updates the preview. **Copy** or Return copies the selection and keeps the window open. **Menu** or ⌘L returns to the compact view with the current search, project and draft.

**All** searches recent clips and saved items together. The other tabs and projects narrow the search. Terms can match the title, project, content or language in any order. For example, `launch shell` finds a Shell snippet named “Launch locally”. Search ignores case and common vowel accents. Image search uses metadata only.

## Projects

1. Open **Saved** with ⌘2 and choose **+ New project**. Library shows the same project picker below the tabs. Enter a name of up to 60 characters and press Return. The new project opens immediately and stays available even when empty.
2. Choose **+ New** in the project to start an item with that project selected. Pick a code format for a snippet. When a project is empty and you have recent clips, **Add from History** lets you name and save one directly.
3. To file an existing item or clip, choose **Edit** or **Save**, then **Choose** beside Project. Search for a project, create one, or select **No project**. You can also type a name in the Project field. Press ⌘Return to save. Each item can belong to one project.
4. To rename or remove a project, open the project picker under **Saved** or in Library. Click the pencil next to the name. Removing a project keeps its items under **Saved** and preserves links.

## Related items

In a saved item's preview, choose **Link** and search for another saved item, including one from another project. Each appears under **Related items** on the other. **Unlink** keeps both items. Deleting one removes its links.

## Delete a clip or clear History

Click the trash icon on any row in the menu or Library. You can also swipe left with two fingers or drag the row to the left with a mouse to reveal **Delete**. Swipe back to hide the action. Escape hides the entire window. A swipe alone never deletes anything.

Check the preview or title, then choose **Delete** or **Cancel**. Deleting a History entry preserves saved copies. Deleting a saved item removes its links and leaves other items, projects and separate History entries intact.

**Clear** removes all of History, even when a search is active. Check the total in the confirmation. Neither action changes the Mac clipboard or deletes original Finder files.

Nido removes its local PNG when the last reference in History or Saved goes away, including when clips age out. Thumbnails are generated in memory. If a file cannot be removed, Nido shows a warning and retries on the next library change or launch. This is ordinary file deletion, with no guarantee of secure erasure or removal from backups.

## Keyboard shortcuts

| Shortcut while Nido is open | Action |
| --- | --- |
| ⌘L | Switch between Menu and Library |
| ⌘W | Close the window and keep capture running |
| ⌘F | Search clips, projects or related items |
| ⌘N | Create an item from the list |
| ⌘1 / 2 / 3 / 4 | Open History, Saved, Code or All |
| ↑ / ↓ | Move through results |
| Return | Copy the selection or first result |
| Space on a menu row | Preview the item |
| ⌫ on a focused row | Ask to delete that clip or saved item |
| ⌘Return | Save in the editor |
| Escape | Hide the menu or Library in one press, even while searching or editing |

## Quick Menu

Right-click the menu bar icon to access up to ten recent clips. **Recently saved** shows up to ten saved items. Select one to copy it, then paste with ⌘V. This AppKit menu reads short labels without loading the full panel.

Turn on **Use Quick Menu by default** in Settings or the Quick Menu to swap the click actions. A normal click then opens the Quick Menu and a right-click opens the full panel. **Search Nido…** opens the panel from the Quick Menu.

## Memory and storage

Nido runs one process for the menu bar, clipboard monitor and native interface. The main panel loads the first time you open it. The compact menu and Library share a SwiftUI view so switching layouts or hiding the panel preserves your search and draft. Quitting Nido discards unsaved drafts.

The app decodes previews one at a time off the main thread. Text, image sizes and macOS graphics caches affect memory usage. Measure startup, browsing with images and the hidden panel separately. The executable's size on disk is independent of its memory footprint.

## Data and privacy

Capture starts paused and remembers your preference. While running, Nido checks for clipboard changes roughly every 180 ms. If an app announces a clip before its contents are available, Nido retries for about 10 seconds. It slows down after the first two seconds and shows a notice if the promised content never arrives. Pause and Clear cancel pending captures.

Nido converts images and compares them with recent copies off the main thread. Copies in very quick succession may appear as a single clip. Repeating text, a file selection or an image with identical PNG bytes moves it to the top. Existing duplicates remain separate until removed. Copying a row from Nido does not add a duplicate.

Nido retains the original Onza Clips bundle identifier and stores JSON and PNG files in `~/Library/Application Support/Onza Clips/` without extra encryption. The app uses no network services. It skips items marked as confidential, temporary or automatically generated. Some apps leave sensitive items unmarked. **Pause** capture before copying them.

Supported items include plain text up to 256 KiB, links, PNG and TIFF images up to 24 megapixels and 16 MiB after PNG conversion, and Finder file references. Files must remain at their original paths. Deleting a reference leaves the file intact.

## Source layout

Nido combines Onza views and domain functions with a handwritten Swift host. The Onza compiler generates additional Swift for the native controls. The build keeps those generated files under `target/` and ships one executable.

- [app.oz](src/app.oz) owns navigation and the current library snapshot. [Onza views](src/views/) define the menu, Library, editor, previews, projects, settings and confirmations.
- [clips.oz](src/clips.oz) handles search, selection and snippet classification. [links.oz](src/links.oz) produces local link labels. Both include Onza tests.
- [native.oz](src/native.oz) declares typed operations. [Platform.swift](src/Platform.swift) implements them in the app process and maps results back to Onza models.
- [macos/](macos/) contains the menu bar host, native window, clipboard monitor, image conversion, library edits and file storage. The host handles macOS events and supplies images to the generated controls.
- [assets/](assets/) contains icons and the [asset notice](assets/NOTICE.md). [docs/images/](docs/images/) contains the earlier screenshots.
- [ClipboardTests.swift](tests/ClipboardTests.swift) verifies capture and persistence. [BindingTests.swift](tests/BindingTests.swift) calls generated functions against an isolated store and private pasteboard.

## Build

Use macOS 14 or later, Xcode with Swift 6 and the macOS 15.4 SDK or newer. You need access to the Onza compiler with the AppKit target. The original Onza 1.9.0 release predates this target. Build the compiler with `cargo build --release --bin onza` in its checkout, then run the following commands in the Nido repository.

```sh
export ONZA=/absolute/path/to/onza/target/release/onza
"$ONZA" check
bash build.sh test
bash build.sh
```

The script generates native views in `target/clips/appkit`, compiles them with the custom macOS host and signs `target/clips/native/Nido.app` locally. It verifies the signature and rejects web assets or direct dependencies on WebKit and JavaScriptCore. The app runs without Node.js, Onza or a separate UI helper.

Save any drafts and quit an older Nido before opening this build. Both versions use the same library and bundle identifier.

```sh
open target/clips/native/Nido.app
```

## Validate

With `ONZA` set as above, run these checks from the repository root. ShellCheck and swift-format are development tools.

```sh
"$ONZA" verify --out target/verify
for file in src/*.oz src/views/*.oz; do "$ONZA" fmt --check "$file" || exit 1; done
shellcheck build.sh
xcrun swift-format lint --strict macos/*.swift src/Platform.swift tests/*.swift
bash build.sh test
bash build.sh
```

`verify` runs the pure Onza tests and emits sources. `bash build.sh test` also compiles the generated views with the native adapter and runs the clipboard and binding tests. Those tests use temporary directories and private pasteboards. They leave the active clipboard and library alone.
