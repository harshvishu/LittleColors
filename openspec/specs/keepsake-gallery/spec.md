# Keepsake Gallery

## Purpose

Let families keep private, durable snapshots of coloring and learning moments and explicitly export selected PNGs through Android.

## Requirements

### Requirement: Private persistent keepsakes

The app SHALL save themed 1080 x 960 PNG keepsakes with title, mode and timestamp in private local storage. Auto-save SHALL default on, capture completions and learning reveals, and debounce Freehand strokes for 900 ms into one entry per drawing session. Manual snapshots SHALL work with auto-save off.

#### Scenario: Reopen saved work

- **WHEN** the app relaunches offline
- **THEN** saved keepsakes remain available newest-first without restoring editable strokes

#### Scenario: Storage fails

- **WHEN** a save fails
- **THEN** the app reports the failure and does not claim success or replace a prior valid image

### Requirement: Gallery management

The Gallery SHALL offer All, Coloring, Freehand and Learning filters, detail view and confirmed deletion, without an arbitrary item cap or automatic pruning.

#### Scenario: Delete a keepsake

- **WHEN** the parent confirms deletion of a selected item
- **THEN** only that keepsake is removed from durable storage

### Requirement: Scoped PNG export

The app SHALL offer system sharing and document-picker PNG export without broad storage permission, automatically uploading nothing.

#### Scenario: Cancel export

- **WHEN** the parent cancels export
- **THEN** the local keepsake remains intact and no successful-share claim is shown
