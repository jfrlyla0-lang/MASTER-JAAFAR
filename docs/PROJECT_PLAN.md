# MASTER.JAAFAR — Project Plan

## Goal
A new Android football analysis and forecasting app. The old My-football project is reference material only and must not be mixed into this repository.

## Product rules
- Cover competitions for which reliable data is available; no arbitrary league whitelist.
- Suppress a market when its required data is incomplete, stale, or unavailable.
- Store data locally in SQLite and keep cached records readable offline.
- Persist immutable pre-match forecasts with model version and input snapshot.
- Settle forecasts only after verified final results.
- Never claim improved accuracy without chronological out-of-sample evaluation.

## Markets
1X2, correct score, goals over/under, BTTS, first-half, corners, and cards — only when the data provider supports the required inputs.

## Initial modeling
Begin with transparent baselines: attack/defence strength, home advantage, opponent adjustment, Elo, Poisson, and Dixon–Coles where validated. Add xG and richer features only with consistent source coverage. Promote a model only after rolling backtests show improvement for that market.

## Delivery sequence
1. Establish Flutter Android app and local database.
2. Integrate and validate reliable fixture/result/statistics sources.
3. Build market-specific baseline forecasts.
4. Add forecast settlement, calibration, and leakage-safe backtests.
5. Expand competition and market coverage based on verified data.
6. Build and test Android release.

## Current limitations
This starter has no live data provider, no historical dataset, no settlement pipeline, and no validated predictive performance yet. The initial Poisson implementation is a mathematical baseline, not a complete match model.
