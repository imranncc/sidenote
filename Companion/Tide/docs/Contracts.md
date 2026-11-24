# Boundary contracts

| Entry | Success | Failure or recovery |
|---|---|---|
| workbook.pack and verify | Version 2, exact digest, contiguous pages and passive PDF | Reject duplicate JSON keys in the Python loader, extra fields, attachments or mismatched bytes. Rebuild the pair. |
| WorkbookBrief.decode | At most 66 MB with 2 MB metadata and 48 MB PDF, 1–800 pages | Validate a sidecar against the original before attachment. The Swift parser alone does not establish duplicate-key rejection. |
| Book and Shelf | SHA-256 plus attempt, one-based page and separate scratch index | Reject missing pages. Load a previous single Book or unversioned Shelf and save a version 2 envelope atomically. Only synthetic formats are covered. |
| Reading | One database per authorized course, cap visible matches at 40 | Deny after revocation. A duplicate location rolls back the transaction. Unlink closes the handle logically before pruning. |
| Preview and Route | At most 512 UTF-8 question bytes, 1200 passage bytes, 256000 image bytes. Crop wins only with images enabled. | Confirm the selected values again. Mock Mac requires a pairing flag. No transport exists. |
| Inbox.finish | Consume a ticket once, append to its course and attempt, return write-back eligibility | Drop canceled, repeated and cross-course results. A changed sheet or path keeps the result in the thread. Sheet equality cannot detect leaving and returning without edits. |
| Book.render | One page from matching bytes, default paper and ink, cue off | Reject swapped paper. Scratch omits the background. No annotations or attachments are required for the output. |

Treat the demo save as local trusted state. A digest identifies bytes, without proving their authorship. Do not use the parser as a general PDF sandbox.
