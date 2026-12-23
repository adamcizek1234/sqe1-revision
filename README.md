# SQE1 Revision

A free Mac app for revising SQE1: short notes on every FLK1 and FLK2 subject, 601 practice questions with explanations, 1,790 flashcards with typed answers and hints, your own flashcards, and timed mock sessions.

## Install

1. Download **SQE1-Revision.dmg** from the [latest release](../../releases/latest).
2. Open it and drag SQE1 Revision into Applications.
3. Open the app. macOS will block it the first time because it isn't registered with Apple. Go to System Settings > Privacy & Security, scroll down and choose **Open Anyway**.

It needs macOS 12 or later and works on Apple silicon and Intel Macs.

## Good to know

- **Progress** is saved only on your Mac, in `~/Library/Application Support/SQE1 Revision`. It isn't sent anywhere.
- **Flagging:** press "Flag a problem" under a question if it looks wrong. The next time the app checks for updates it sends the developer the question, your reason, any details you typed and the app version, using a Google Form. It doesn't send your name or progress. The developer's reply then shows on the question and under Progress.
- **Updates** to questions and features download by themselves. Press "Update ready: reload" at the top of the window, or reopen the app. The app checks GitHub when it opens and every six hours.
- **Accuracy:** the questions and notes were written with AI and have not been reviewed by a lawyer. If something disagrees with your course materials, trust your course materials. The law is meant to be as at 11 September 2026, the cut-off for the January 2027 sitting.
- This is an independent study aid. It isn't affiliated with or endorsed by the SRA, and it isn't legal advice.

## Changing the content

- `content/` and `more/` hold the notes, questions and flashcards. `template.html` is the app itself. `python3 build.py` checks everything and builds `index.html`.
- Don't reword an existing question unless it's wrong: saved progress is tied to its wording.
- `mac/build.sh` builds the app and .dmg. `mac/release.sh 1.0.1 "What changed"` releases an update.
- `mac/reply.sh <question id> review|fixed|ok "note"` answers a flagged question. Replies are kept in `flags/replies.json`, which is public.
- Updates are signed. The private key stays outside this repo, and installed copies reject anything not signed with it.
