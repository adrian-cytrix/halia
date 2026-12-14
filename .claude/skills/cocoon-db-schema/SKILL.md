---
name: cocoon-db-schema
description: Add or change a Halia Cocoon DB collection (@Collection *Doc model, indexes, cocoon.lock), its mapper and repository, or port a Firestore collection to Cocoon, using int *Minor money fields, MoneyCodec, transactions and aggregates. Use for any data-layer, schema, repository or money-storage work.
---

> **Update 2026-11-22:** Firebase has been removed entirely (Auth, Firestore, config, import). Halia has no sign-in and one on-device database, `halia.cocoon`. Sections below about sign-in, uids, `AuthRepository`, `FirebaseAuth` or the Firestore import are historical; see `CLAUDE.md` for the current state.

# Cocoon DB schema and repository

Reference: `docs/db-and-domain.md` (Money, Cocoon setup, Cocoon document models, Atomic money operations, Repositories) and `docs/migration-zerosum-to-halia.md` Part 3. Cocoon is `package:cocoon` with `cocoon_generator`. Check generated names (`expenses`, `ExpenseDoc$.occurredAt`) in the `.cocoon.dart` part after building. Don't guess them.

## Facts to keep in mind

- Cocoon is **local and on-device**, with SQLite underneath and no web support. Each signed-in user has their own file, `halia-<uid>.cocoon`, opened in the get_it `'session'` scope by `UserDatabase`. Firebase Auth still handles sign-in.
- The `*Doc` class **is** the schema. Field numbers are pinned in the committed `cocoon.lock`. Every `where`/`orderBy` needs a declared index, or it throws `MissingIndexException`.
- Aggregates (`sum`, `count`, `groupBy`) read only indexed or `@Mirrored()` columns.
- Inside `db.runTransaction((tx) async { … })`, every read and write must go through `tx`.

## Rules

- **Money:** `final int <name>Minor` + `final String currency` in `*Doc`. Per-share prices (`priceMinor`, `averageCostMinor`) use `kPriceScale` (4). Never `double` for money.
- **Conversion:** `MoneyCodec` is the only int ↔ `Decimal` conversion. It is called only from `lib/data/mappers/` and the Firestore import. `encode` throws on unrounded values, so round first with an explicit `MoneyRounding`.
- **Collections:** top-level, plural snake_case. The document id is the entity id (no `id` field). No `ownerId` (the file is the owner). No soft delete.
- **Timestamps:** `DateTime` for instants (`occurredAt`, `createdAt`, `updatedAt`, stored UTC), plus a `@Mirrored() int occurredOn` (local yyyymmdd) when month or day grouping is needed.
- **Defaults:** give every new field a constructor default, because older documents decode missing fields to it.
- **Isolation:** `*Doc` classes never leave `lib/data/`, and `lib/domain/` never imports `package:cocoon`.
- **Atomicity:** any write that changes a balance (expense, income, transfer, stock trade) is one repository method using `runTransaction`. Running totals like budget *spent* are aggregates, not stored fields.

## Steps

1. **Spec:** list the fields (Dart type, default, `*Minor` scale), every query with the index that serves it, and every total or group with its mirrored column. Add the result to the Collections table in `db-and-domain.md`.
2. **Legacy check (porting from Firestore):** read the Firestore repository and the model's `fromMap`. Note doubles, `Timestamp` vs ISO dates, read-time defaults (`averageCost ?? price`, `totalWithFees ?? price * shares`) and `FieldValue.increment` side effects. Decide each one explicitly for the mapper and the import.
3. **Doc model:** create `lib/data/cocoon/docs/<entity>_doc.dart` with `@Collection('<name>')`, `@Index([...])` / `@Indexed()` / `@Mirrored()`, `part '<entity>_doc.cocoon.dart';`, a const constructor with defaults, and a hand-written `copyWith`. Export it from `docs/docs.dart` and add its adapter to `UserDatabase.collections`.
4. **Generate:**
   ```sh
   dart run cocoon_generator:migrate                          # answer rename/backfill prompts deliberately
   dart run build_runner build --delete-conflicting-outputs
   ```
   Commit `cocoon.lock` and any new `lib/cocoon_migrations/` files. Don't commit `*.cocoon.dart` or `cocoon_schema.g.dart`. For a type change, implement the conversion stub `migrate` creates and test it.
5. **Domain model:** change `double` amounts in `lib/domain/models/<entity>.dart` to `Money` (or `Decimal` at `kPriceScale` for prices). Remove `toMap`/`fromMap`. Keep `Equatable` and `copyWith`.
6. **Mapper:** `lib/data/mappers/<entity>_mapper.dart` with `DocSnapshot<XDoc>.toDomain()` (the id comes from `snap.id`) and `X.toDoc(now:, createdAt:)`.
7. **Interface:** update `lib/domain/repositories/<entity>_repository.dart`. Remove `userId` params, add atomic operations (`transfer`, `recordTrade`) and aggregate streams (`watchSpent`), and throw typed `Failure`s.
8. **Implementation:** `lib/data/repositories/cocoon_<entity>_repository.dart` with `@Scope('session')` (and `env: ['cocoon']` while Firestore exists), injected with `Cocoon` and `Clock`. Lists come from `query.watch()` → `page.docs`, long lists page with `.limit()` + `startAfter(cursor)`, and balance changes go inside `runTransaction` via `tx.*`. Map `MissingIndexException` and storage errors to `StorageFailure`.
9. **Import (when porting):** extend the in-app per-user Firestore → Cocoon import. Legacy doubles go through `MoneyCodec.fromLegacyMajor` and inexact values are reported. Keep the Firestore ids, make it idempotent (`set` upsert), verify counts and balances, and guard it with the `imported_from_firestore` prefs flag. Never put credentials in source.
10. **Tests** (real Cocoon on a temp file, closed in `tearDown`):
    - Mapper round-trip with PHP (2), JPY (0), price scale 4, negatives and zero.
    - Repository: `watch` emits the mapped list in index order, filters work (no `MissingIndexException`), and the aggregate total is exact.
    - Atomicity: when a transaction body throws partway (for example a missing account), neither the expense nor the balance changed.
    - Migration conversion functions, if any.
    - Import mapping for a legacy document with `0.1 + 0.2`-style doubles and both date formats.
11. **Verify:** `dart format --output=none --set-exit-if-changed . && dart analyze --fatal-infos && flutter test`, plus `dart run cocoon_generator:migrate --check`. A `grep -n double` over `lib/data/cocoon/docs lib/data/mappers lib/domain/models/<entity>.dart` must show no money fields.

## Report

Include the schema table and indexes, the lock and migration changes, the legacy decisions from step 2, and test results. Flag anything that needs the user: turning on the import for real users, switching the default environment to `cocoon`, or removing Firestore.
