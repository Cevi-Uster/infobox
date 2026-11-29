# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

WordPress plugin "Chäschtlizettel" (Infobox) for Cevi Uster. Groups (Stufen) publish info about their next meeting. Pages embed it via shortcode `[chae stufenid="N"]`. A companion mobile app consumes the REST API and posts a drop-out form via Contact Form 7. README is German.

All code lives in `chaeschtlizettel/` (the plugin dir). Requires PHP >= 8.0. No build, lint or test tooling exists. Test with the Podman environment in `testenv/` (WordPress + CF7 + Mailpit, seeded data): `podman compose -f testenv/compose.yaml up -d`. See `testenv/README.md`. Tests (run against the running env, also in CI): `testenv/test.sh` (REST read + CF7 guard), `testenv/test-features.sh` (add/delete Stufen and members, create/change Chäschtlizettel, both dashboard widgets). Shared helpers in `testenv/lib.sh`.

## Architecture

- Plugin derived from Michael Simpson's "WordPress Plugin Template". Class chain: `Chaeschtlizettel_Plugin` extends `Chaeschtlizettel_LifeCycle` extends `Chaeschtlizettel_InstallIndicator` extends `Chaeschtlizettel_OptionsManager`. Boilerplate (install state, options, settings page) sits in the base classes. Plugin logic sits in `Chaeschtlizettel_Plugin.php`.
- Bootstrap: `chaeschtlizettel.php` (PHP version check) → `chaeschtlizettel_init.php` → `install()` or `upgrade()`, then `addActionsAndFilters()`.
- `Chaeschtlizettel_Plugin.php` holds DB schema (`installDatabaseTables`), version-gated migrations (`upgrade()`), the shortcode `chae` (`showChaeschtli`), the dashboard widgets, the `wp_ajax_SaveNewChaeschtli` handler, and the admin settings page with Stufen / Stufen-member tabs. The settings page is a top-level admin menu entry (`addSettingsSubMenuPage()` override, `add_menu_page` at position 59.5, directly above Appearance). Old `plugins.php?page=...` bookmarks are forwarded by `redirectLegacySettingsUrl()`.
- Three tables, named via `prefixTableName()` (WP prefix + lowercased plugin prefix): `stufen` (group, incl. `email`), `match_user_stufen` (WP user to Stufe), `chaeschtlizettel` (one row per Stufe, keyed by `stufen_id`).
- Schema changes: update `installDatabaseTables()` AND add a version-gated step in `upgrade()`. Bump `Version:` in the header of `chaeschtlizettel.php`. `upgrade()` saves the new version only if all steps succeed.
- `Chaeschtlizettel_REST_Server.php`: REST namespace `chaeschtlizettel/v1` with routes for `stufen`, `stufenmember`, `chaeschtlizettel/{id}`. Write routes (insert/update/delete) use JSON bodies and require `manage_options`. Read routes are public. Each write route has a `JSON_Schema_*.json` file in the plugin root, served via the route `schema` callback.
- `Chaeschtlizettel_CF7_Guard.php`: `wpcf7_posted_data` filter for CF7 form ID `CHAESCHTLI_APP_FORM_ID` (1510). It replaces `destination-email` with the site admin email unless the address exists in `stufen.email`. This stops the form from mailing arbitrary recipients.
- Releases and auto-update: every merge to `master` that touches `chaeschtlizettel/**` runs `.github/workflows/release.yml`. It picks the next version with `.github/scripts/next-version.sh` (latest `v*` tag with minor + 1, or the `Version:` header when that is higher, e.g. a manual major bump), stamps it into the zip only (no commit to `master`), and creates GitHub Release `vX.Y` with `chaeschtlizettel.zip`. The vendored `lib/plugin-update-checker` (PUC 6.0, bootstrapped at the end of `chaeschtlizettel.php`) offers that asset as a WordPress update. Override the repo URL with constant `CHAESCHTLI_UPDATE_URL`. Update-list icons come from `chaeschtlizettel/assets/` (`icon-128x128.png`, `icon-256x256.png`, `icon.svg`) of the *installed* version, so a new icon shows only after one update.
- Frontend: `forms/` holds PHP templates (public shortcode output, dashboard widget form). `js/chaeschtlizettel.js` submits the dashboard form via AJAX. `js/chaeschtli.settings.js` drives the settings page tables (Tabledit) against the REST API.
- Dates are stored as `datetime` and parsed with `DateTime::createFromFormat('Y-m-j H:i:s', ...)`. A meeting counts as expired when `von` date is before today.
