# Privacy

Pagewick is a PDF reader that works entirely on your phone. It collects nothing and sends nothing.

## No internet access

Pagewick's release builds do not have Android's internet permission, so the app cannot connect to the internet. There are no ads, no analytics, no crash reporting services and no accounts.

When you tap a web link inside a PDF or on the About screen, Pagewick asks first and then hands the link to your browser. From then on, what happens is up to that browser.

## What stays on your phone

Pagewick keeps the following in its private app storage. Other apps can't read it.

- **Your library:** which PDFs you opened and when, and the page and zoom you left them at. Later versions will add bookmarks and notes here too. Each PDF is identified by a fingerprint (SHA-256) of its contents.
- **Thumbnails:** small pictures of the first page, used in the Recent list.
- **Imported copies:** when another app shares a PDF that Pagewick can't open where it is (for example from Gmail or WhatsApp), Pagewick keeps a copy. You can see and delete these in Settings → Imported copies.
- **Settings:** theme, default reading mode and similar preferences.
- **Logs:** a small log of errors, used to find bugs. File locations in the log are shortened to the file name. The log never contains the text of your documents or any passwords.

Uninstalling Pagewick deletes all of this.

## Permissions

- **All files access** (optional): lets Pagewick list and open the PDFs on your phone where they are, without copying them. You can say no and still open PDFs shared from other apps.

## Sharing logs

The log only leaves your phone if you choose to send it: Settings → About → Share logs shows you its full contents first, then lets you pick an app to send it with.

## Changes

If this ever changes, this file will change with it. Its history is public in the repository.

## Contact

Questions or concerns: open an issue at <https://github.com/Armaan730/PageWick/issues>.
