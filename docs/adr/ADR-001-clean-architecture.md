# ADR-001: Feature-First Clean Architecture & Layer Boundaries

- **Status:** Accepted
- **Date:** 2026-12-04

## Context

The Stock & Sales Management System is an offline-first Arabic (RTL) Android application backed by local SQLite storage and local document image files. Multiple features (products/units, stock movements, sales/invoicing, cashbox, reports/PDF export, offline document scanner, backup/restore, settings) will be developed in parallel while maintaining strict accounting and inventory invariants.

## Decision

1. **Feature-First Clean Architecture Layout**
   Organize `lib/` into shared infrastructure (`lib/core/`) and isolated feature modules (`lib/features/<feature>/`):
   - `lib/core/`: shared pure-Dart domain primitives (`Money`, `ScaledQuantity`, failures/exceptions, date/clock abstractions), plus presentation/infrastructure utilities (theme, formatting, database helper, router, common widgets) separated so pure-Dart domain code never pulls in Flutter/SQLite dependencies.
   - `lib/features/<feature>/domain/`: Entities, Value Objects, Repository interfaces (abstract contracts), and UseCases.
   - `lib/features/<feature>/data/`: SQLite datasources, DAOs/mappers, local file storage adapters, and Repository implementations.
   - `lib/features/<feature>/presentation/`: Flutter screens, widgets, Riverpod providers/notifiers, and form/view state.

2. **State Management & Navigation**
   - **State Management:** `flutter_riverpod` for dependency injection and reactive UI state.
   - **Routing:** `go_router` supporting the 5-tab bottom navigation shell (الرئيسية، المبيعات، المخزون، الخزنة، التقارير) and secondary routes (المنتجات، وحدات القياس، الإعدادات، مسح المستندات، النسخ الاحتياطي).

3. **Strict Layer Dependency & Pure-Dart Domain Rules**
   - `domain/` MUST remain **Pure Dart**: zero imports of `package:flutter/...`, `package:flutter_riverpod/...`, `package:go_router/...`, `package:sqflite...`, `dart:io`, or `dart:ui`, and zero imports from any `data/` or `presentation/` directory.
   - `presentation/` MUST depend ONLY on `domain/` UseCases/entities/value objects/failures (and UI/core presentation modules) — never directly on `data/` implementations, `domain/repositories/`, SQLite, or DAOs.
   - Repository-to-UseCase Riverpod provider wiring lives in composition-root modules (`lib/core/di/` or `lib/app/`), keeping `presentation/` isolated from `data/` and repository contracts.
   - `data/` implements `domain/` contracts and MUST NOT import `presentation/`.
   - `core/` MUST NOT import `features/` (except composition modules `core/di/` and `core/router/`), and `core/domain/` (or any `core/` file transitively imported by `domain/`) MUST remain Pure Dart.
   - An automated architecture check script (`tool/check_architecture.dart`) enforces these import rules in CI on every commit and pull request.

## Consequences

- Business rules (stock availability, atomic sale posting, reversal validation, opening balance zero-adoption, daily reporting aggregation) can be tested quickly in pure Dart without Flutter widget trees or platform channels.
- Parallel work across features stays decoupled behind `domain/` interfaces.
- Developers must route all UI interactions through UseCases rather than calling repositories or SQLite directly from widgets or notifiers.
