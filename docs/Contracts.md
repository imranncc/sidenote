# Contracts

| Boundary | Accepted | Failure and recovery |
|---|---|---|
| Guide | Closed v2 schema, 2 MB metadata, 48 MB PDF, 66 MB total and up to 800 pages | A standalone guide needs exact bytes and the same ID on revision. Reopen the matching paper. |
| Plain PDF | Coordinated file read up to 125 MB, unlocked, 1–800 pages | Supply the original after corruption. A changed digest starts a different edition. |
| Study plan | Version 1, bounded prose and stable step IDs | An existing ID with different content fails. Keep the installed plan. |
| Shelf | Unique page UUIDs and an in-range active index, legacy or known layout version | Lock on load failure. An older exercise page yields focus to a regular note without discarding the exercise. |
| Reading | One scoped bookmark and index per linked course folder | Failed reads keep a last good passage. Disconnect removes linked results and preserves manual imports. Placeholder simulation uses local files. |
| Question | Synthetic provider choice, project and optional sample chat. Images default off. Previous image needs current image and a 3.2 MB combined budget. | Recheck image permission for both sheet and crop. The preview describes context. No network send exists. |
| Stream | In-process envelope under 4.8 MB, up to 12008 frames and 100000 UTF-8 response bytes | A missing final, extra frame or provider error throws. No encryption or transport claim is made. |
| Late reply | Same course, original sheet still present, active identity and pen revision required for drawing | A same-workbook turn can leave a reply in the origin chat. A different workbook cancels the task. |
| Export | Active workbook pages or current sheet. A hidden or excluded tutor layer is removed from the export copy. | A missing original or unreadable drawing stops a native export. Keep the editable source. |

The author CLI rejects duplicate JSON keys. Test each parser independently. Use only the provided fixtures.
