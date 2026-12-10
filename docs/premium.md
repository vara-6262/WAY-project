# WAY Premium: modello freemium e configurazione

## Cosa è gratis e cosa è Premium

Il ciclo base è completo e gratis: task, check-in, salute, ruggine, level up
(con le task compagne), pacchetti (anche quelli per le dipendenze), export e
import manuale del backup.

| | Gratis | Premium |
|---|---|---|
| Ambienti | 3 | illimitati |
| Task esplicite per ambiente | 5 | illimitate |
| Task nella Core Session | 5 | illimitate |
| Astinenze create dall'utente | 2 (quelle dei pacchetti non contano) | illimitate |
| Pacchetti | tutti | tutti |
| Trend | 7 e 30 giorni | anche lo storico lungo |
| Scoperte sui dati, backup automatico e sync, widget, temi | | in arrivo (aggancio già pronto) |

I limiti sono costanti in `FRONTEND/lib/premium/premium_config.dart`
(`FreeLimits`, `null` = nessun limite). Valgono solo per le aggiunte: chi ha già
più roba (backup importato, dati creati prima del paywall) non perde niente.

## Interruttore

Il paywall è **spento di default**: senza flag l'app si comporta come prima.

```
flutter run --dart-define=WAY_PAYWALL=true \
  --dart-define=RC_GOOGLE_API_KEY=goog_xxx
```

Dal menu sviluppatore (7 tap sulla versione in Account) si può accendere o
spegnere il paywall sul dispositivo e simulare Premium senza comprare.

## Nel codice

- `premiumProvider` / `isPremiumProvider`: l'unico controllo "è premium?".
- `Limits` (`lib/premium/limits.dart`): controlli puri sui limiti, testati.
- `passLimit(context, ref, Limits.xxx(...))`: se il limite è superato apre il paywall.
- `requirePremium(context, ref, PremiumFeature.xxx)`: aggancio per le funzioni premium future.

## Da configurare prima di vendere

1. **Google Play Console**: profilo pagamenti (dati fiscali; con vendite dall'Italia
   valuta la P.IVA col commercialista).
2. **Prodotti in Play Console** (Monetizza > Prodotti):
   - abbonamento `way_premium_monthly` (base plan mensile);
   - abbonamento `way_premium_yearly` (base plan annuale);
   - prodotto a pagamento singolo `way_premium_lifetime`.
   L'app deve essere caricata almeno in un canale di test interno perché i prodotti siano acquistabili.
3. **RevenueCat** (gratis sotto i 2.500 $/mese di incassi):
   - crea il progetto e collega l'app Android (package `com.vara.tracker`) con
     le credenziali del service account di Google Play;
   - crea l'entitlement `premium` e collegaci i tre prodotti;
   - crea l'offering `default` (corrente) con i package Monthly, Annual e Lifetime;
   - copia la chiave pubblica Android (`goog_...`) e passala con `--dart-define=RC_GOOGLE_API_KEY=...`.
4. **Tester di licenza** in Play Console per provare gli acquisti senza pagare.
5. **Privacy e termini** sulla landing: aggiungere RevenueCat come responsabile
   del trattamento (riceve un id anonimo e lo storico acquisti, nessun dato delle abitudini).
