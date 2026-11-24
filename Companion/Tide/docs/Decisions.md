# Design decisions

### 1 · Identify an edition by its bytes

Titles collide and a renamed copy should resume. Hashing the PDF keeps the guide replaceable. A harmless PDF metadata change creates another edition, so preserve the exact original. A separate attempt key lets a student practice again.

### 2 · Keep a copy of the paper independent of search

A linked bookmark alone would make work disappear when access expires. The bundled lesson survives index removal. This costs space. The exercise simulates permission changes and leaves actual Files coordination for device review.

### 3 · Separate routing from drawing

Canceling on every navigation loses useful replies. Drawing every completion risks marking the wrong sheet. Keep a conversation for the original attempt and compare sheet and stroke state before drawing. A generation counter would also catch navigation away and back.

### 4 · Compose a fresh share

Hiding a view in a screenshot depends on view state. A fresh PDF can omit whole layers and retain vector strokes. The trade-off is a fixed page size and a separate renderer to test. Pixel comparisons catch visual leakage and an independent PDF reader checks embedded content.
