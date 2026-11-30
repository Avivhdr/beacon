# Changelog

## 1.5.0

Unread now shows who opened each pull request.

- The line under a pull request's title starts with the author's avatar and login. On your own pull requests it says YOUR PR.
- The avatar turns grey when you have read everything on that pull request.
- Avatars load from avatars.githubusercontent.com. Beacon does not send your token there.

## 1.4.0

Unread now shows less activity from pull requests that are not yours.

- Before, after you commented on someone else's pull request, all later comments and reviews with text from anyone came into Unread.
- Unread no longer shows these items on pull requests that are not yours: new comments from other people, approvals with a note, and change requests. These are for the author, even if you reviewed the pull request.
- Unread still shows mentions of you or your team, replies in inline threads you wrote in, and comments that quote you.
- On the conversation tab, people reply by quoting your comment. Beacon now shows that as a reply to you.

## 1.3.0

Each of your pull requests now has one status in the Mine header.

- Each pull request sits on one line: Ready, To fix, Failing CI or Waiting. The lines sum to the Mine count.
- Click a line to show only those pull requests. Click it again to show all of them.
- To fix now includes merge conflicts.
- Each row has tags that show its state. The first tag gives the reason for its line.

## 1.2.0

- The Mine tab shows your recently merged pull requests under the Mine count. Merged items have no count.
- Animations and rendering use less CPU.
- While the panel is hidden, Beacon drops its views to use less memory.

## 1.1.0

- The Unread tab groups each day's items by pull request. A group header folds. On hover, it opens the pull request or marks all of its items read.
- Each row shows a link button on hover and has "Copy Link" in its right-click menu. Unread items copy the link to the comment or review. Group headers copy the link to the pull request.
- Each group header in the Mine tab has a control that folds all of its repositories. When all are folded, it unfolds them.

## 1.0.0

First public release of Beacon.

Beacon is a macOS menu bar app. It shows unread GitHub activity, pull requests that need your review, and your own open pull requests.

- The token comes from `gh` and stays on the Mac. Beacon talks only to `api.github.com`.
- Review filters live in the panel. The config file is `~/.config/beacon/config.json`.
- Signed updates. The app checks for them once a day.
