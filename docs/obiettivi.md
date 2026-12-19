# Sistema degli Obiettivi — specifica di design

> Stato: **bozza di design, revisione 2**, nessuna implementazione ancora.
> Revisione 1: brainstorming del 13/12/2026 (PR #28). Revisione 2: feedback sulla PR #28.
> Revisione 2.1: definizione netta di task (input) e obiettivo (risultato).
> Le costanti indicate come *tarabili* sono punti di partenza, da regolare con i dati
> reali come già fatto per ruggine e bonus.

## Indice

1. [Principi](#1-principi)
2. [Terminologia e legame con il codice](#2-terminologia-e-legame-con-il-codice)
3. [Anatomia di un obiettivo](#3-anatomia-di-un-obiettivo)
4. [Consistenza e traguardo](#4-consistenza-e-traguardo)
5. [La task valore e la rilevazione](#5-la-task-valore-e-la-rilevazione)
6. [Curve e passi](#6-curve-e-passi)
7. [L'albero di task (task seed)](#7-lalbero-di-task-task-seed)
8. [Pack o seed: valutazione](#8-pack-o-seed-valutazione)
9. [Task boostate](#9-task-boostate)
10. [Obiettivi a bassa correlazione: vita sociale](#10-obiettivi-a-bassa-correlazione-vita-sociale)
11. [Wizard ed editor](#11-wizard-ed-editor)
12. [Premium](#12-premium)
13. [Punteggio: ruggine e allineamento](#13-punteggio-ruggine-e-allineamento)
14. [Benchmark di efficienza delle task](#14-benchmark-di-efficienza-delle-task)
15. [Riepilogo settimanale](#15-riepilogo-settimanale)
16. [Congelamento per inattività](#16-congelamento-per-inattività)
17. [Ricompense: solo badge](#17-ricompense-solo-badge)
18. [Fine obiettivo e mantenimento](#18-fine-obiettivo-e-mantenimento)
19. [Catalogo iniziale](#19-catalogo-iniziale)
20. [Impatti sul codice esistente](#20-impatti-sul-codice-esistente)
21. [Fasi di implementazione](#21-fasi-di-implementazione)
22. [Futuro (fuori scope)](#22-futuro-fuori-scope)
23. [Domande aperte](#23-domande-aperte)

---

## 1. Principi

1. **L'app valuta, l'utente agisce.** Niente autovalutazioni. Si usano solo dati
   osservabili: task completate, quantità registrate, misure oggettive (peso, saldo).
2. **I punti restano sulle task.** Gli obiettivi danno direzione, passi e badge,
   non punti propri.
3. **Mai punire il rallentamento.** Se il ritmo cala si allunga la roadmap e si
   aggiungono passi.
4. **Ogni passo è raggiungibile entro un mese.**
5. **Nessuna eccezione per tema.** Niente regole speciali per la salute o per
   altri ambiti: tutte le curve sono prudenti per costruzione (sezione 6.4) e
   nessun obiettivo prescrive diete o allenamenti.
6. **Niente domande personalizzate per tipo di obiettivo.** Ogni eccezione
   complica l'app e chiede dati personali. Un obiettivo si crea con le stesse
   tre informazioni: modello, partenza, arrivo.
7. **Tutto pre-generato.** Le task di un obiettivo arrivano già scritte, con gli
   upgrade già programmati. Si personalizza al massimo l'orario.
8. **Riusare le meccaniche che esistono.** Level up, task compagne, ancore,
   ruggine, streak: l'obiettivo le combina, non ne inventa di parallele.

---

## 2. Terminologia e legame con il codice

| Termine | Significato | Dove vive oggi |
|---|---|---|
| Task | Abitudine con livello, criteri, giorni, finestra | `Task` in `lib/models/models.dart` |
| Tipo di task | `complete` (check), `measure` (number), `maintenance`, `abstinence` | `TaskKind` |
| Ruggine | Trascuramento [0,1]; pesa i punti della task fino a ×2 e mette in pausa il bonus | `Task.rust`, `rustWeightOn`, `bonusHealthOn` |
| Task compagna | Task nata al level up di un'altra, legata al suo livello | `Task.companionOf`, `companionLevel` |
| Ancora | Identità condivisa di una task tra blueprint (`wake`, `breakfast`…) | `anchorKey`, `triggerAnchorKey` |
| Pack | Blueprint di task con upgrade pre-scriptati | `HabitPack`, `TaskSeed`, `PackUpgrade` |
| Presenza | Giorno in cui l'utente ha interagito; i giorni assenti sono neutri | `presentDays`, `wasPresent` |

Termini nuovi:

| Termine | Significato |
|---|---|
| **Obiettivo** (`Goal`) | Traguardo con partenza, arrivo, task valore e roadmap di passi |
| **Modello di obiettivo** | Obiettivo pre-confezionato nel catalogo |
| **Task valore** | La task che definisce il valore dell'obiettivo |
| **Task seed** | La radice dell'albero di task dell'obiettivo (spesso coincide con la task valore) |
| **Albero di task** | La task seed più le task che sblocca con i level up |
| **Task boostata** | Task con una meccanica speciale, non disponibile nel wizard classico |
| **Passo** | Tappa intermedia della roadmap, raggiungibile entro ~1 mese |
| **Pausa** | Stato dell'app congelata per inattività |

---

## 3. Anatomia di un obiettivo

### 3.1 Task e obiettivo: la regola

- **Task = input.** Un comportamento che controlli: quello che fai. Si misura in
  volume, costanza e qualità.
- **Obiettivo = risultato.** Qualcosa che alla fine hai in mano, a prescindere da
  come ci sei arrivato.

**Test di validità:** *"Se arrivo a questo valore, ho qualcosa che prima non avevo?"*

| Candidato | Passa il test? | Quindi |
|---|---|---|
| Perdere 5 kg | sì | obiettivo |
| Correre 10 km di fila | sì | obiettivo |
| Superare 30 CFU / 5 esami | sì | obiettivo |
| Avere 3.000 € da parte | sì | obiettivo |
| Studiare 15 ore a settimana | no | task (o identitario) |
| Mangiare 1.800 kcal al giorno | no | task |
| Correre 3 volte a settimana | no | task |

**L'eccezione sono gli identitari:** lì il risultato *è* il comportamento
mantenuto nel tempo ("essere ordinato" significa fare ogni giorno le cose da
persona ordinata). Per questo sono gli unici obiettivi valutati sulle task stesse.
"Studiare 15 ore a settimana" quindi non è un obiettivo numerico: è una task,
oppure un identitario ("essere uno studente costante").

### 3.2 Come le task toccano la roadmap

- **La curva e il ritmo si calcolano solo dal risultato** (rilevazione o
  massimo di una prestazione). Le task non spostano mai la curva da sole: fare
  più ore non fa avanzare l'obiettivo, lo fa passare un esame.
- Le task entrano in tre modi:
  1. **fanno crescere l'albero**: i loro level up sbloccano rami (più input);
  2. **alimentano il benchmark**: aderenza alta e risultato fermo significa che
     sono le task sbagliate (sezione 14);
  3. **mostrano lo sforzo** nel riepilogo (volume e record), senza confonderlo
     con il progresso.
- **Risultati rari** (esami): i passi si agganciano agli eventi invece di essere
  mensili (6.3). Tra un evento e l'altro il progresso visibile è la crescita
  dell'albero.

### 3.3 Componenti

Ogni obiettivo ha:

1. **un modello** dal catalogo (o un modello personalizzato, premium);
2. **una task valore**, spesso boostata, da cui si legge il risultato corrente;
3. **una valutazione**: di consistenza o di traguardo (sezione 4);
4. **partenza e arrivo**;
5. **una curva** e la roadmap di passi che ne deriva;
6. **un albero di task**: la task seed e le eventuali task supplementari che si
   sbloccano con i level up. In molti obiettivi basta la sola task seed.

Non esistono più due famiglie separate (numerici e identitari) con meccaniche
diverse. Esiste un solo oggetto, e cambiano la valutazione e la forma dell'albero:

| | Valutazione | Valore | Albero |
|---|---|---|---|
| **Identitario** (ordine, routine, studente costante) | consistenza | salute e livello delle task dell'albero | più rami |
| **Risultato** (peso, risparmio, 10 km, esami) | traguardo | massimo di una prestazione o ultima rilevazione | seed (l'input principale) più eventuali supporti |
| **Astinenza** | consistenza | streak della task boostata | solo la seed |

---

## 4. Consistenza e traguardo

Sono due sistemi di valutazione diversi e non si possono nascondere: cambia il
modo in cui si legge il valore. Però **non li sceglie l'utente**: è scritto nel
modello di obiettivo. Con la regola della sezione 3.1 la scelta è automatica:
**gli obiettivi di risultato sono di traguardo, gli identitari e le astinenze
sono di consistenza.**

**Obiettivo di consistenza** (solo identitari e astinenze). Il risultato è il
comportamento mantenuto.

- Valore: salute e livelli delle task dell'albero (identitari) o streak (astinenze).
- Il valore **può scendere**: se smetti, la ruggine sale e l'obiettivo arretra.

**Obiettivo di traguardo.** Misura un risultato che, una volta ottenuto, resta.

- Valore: **massimo raggiunto** in una prestazione (es. 10 km di corsa di fila), oppure
  **ultima rilevazione** quando la grandezza è uno stato (peso, saldo).
- Un passo raggiunto resta raggiunto.

| Modello | Valutazione | Lettura del valore |
|---|---|---|
| Esami / crediti | traguardo | totale superati (rilevazione a evento) |
| Correre 10 km | traguardo | massimo |
| Peso | traguardo | ultima rilevazione (media di 7 giorni se più fitte) |
| Risparmio | traguardo | ultima rilevazione |
| Ordine, routine, focus | consistenza | salute e livelli dell'albero |
| Astinenza | consistenza | streak |

---

## 5. La task valore e la rilevazione

Ogni obiettivo ha **una sola task valore**. Le altre task dell'albero servono a
raggiungerlo ma non definiscono il valore.

La task valore misura il **risultato**, mai lo sforzo. Ammesse:

- **massimo di una task number di prestazione** (distanza della singola corsa,
  carico massimo): è il caso più semplice e il primo da implementare;
- **rilevazione** di uno stato (peso, saldo);
- **rilevazione a evento** di un risultato discreto (esame superato, con i crediti).

Non ammessi come valore: somme e medie di volume (ore, sessioni, km totali),
che restano input.

**Rilevazione** (peso, saldo, esami): la task valore è una **task di
rilevazione boostata**, settimanale nel weekend per gli stati, a evento per i risultati discreti. Non è un'autovalutazione ma
l'inserimento di un dato misurato. Si registra come una number (il valore
inserito è la misura), non dà punti per il valore in sé ma per averla fatta
(come un check), così non premia un numero "buono" né punisce uno "cattivo".

---

## 6. Curve e passi

### 6.1 Dati di partenza

- **partenza** `V0`: il valore corrente della task valore alla creazione;
- **arrivo** `V1`;
- **curva**: scritta nel modello;
- **durata stimata iniziale** `T0`: proposta dal modello in base alla distanza.

**La durata iniziale è dichiaratamente una stima imprecisa.** L'anteprima lo dice
("stima di partenza, verrà corretta sui tuoi dati") e la roadmap si corregge da
sola con il ritmo reale (6.3).

### 6.2 Le curve

Frazione di avanzamento `f(u)` in `[0,1]`, con `u = t / T`.
Valore atteso: `V(t) = V0 + (V1 − V0) · f(t/T)`.

| Curva | `f(u)` | Esempi |
|---|---|---|
| **Lineare** | `u` | Risparmio, esami/crediti nell'anno |
| **Saturante** | `(1 − e^(−k·u)) / (1 − e^(−k))` | Peso, tempi e distanze di corsa, forza |
| **Accelerata** | `(e^(k·u) − 1) / (e^k − 1)` | Follower, pubblico, crescita con effetto rete |
| **A S** | logistica normalizzata | Apprendimento di una skill |
| **A gradini** | scalini fissi con plateau di consolidamento | Sveglia anticipata, riduzioni graduali |

`k` è la curvatura (*tarabile*, default 3).

**Soldi: solo il risparmio.** Esiste un solo modello, "Risparmio", lineare.
L'investitore non ha un modello: il risultato dipende dal mercato più che da lui,
e nella pratica il suo comportamento è versare periodicamente, cioè un
risparmio. L'imprenditore usa l'obiettivo personalizzato premium.

### 6.3 Passi e adattamento

La distanza tra i passi è fissata **nel tempo**:

1. durata massima di un passo `H = 30 giorni` (*tarabile*, minimo 14);
2. numero di passi `N = ceil(T / H)`;
3. il passo `i` scade a `t_i = i · T / N` e vale `V(t_i)`, arrotondato a una
   granularità leggibile (0,5 kg, 50 €, 1 esame…).

**Passi agganciati agli eventi.** Quando il risultato arriva solo in momenti
precisi (sessioni d'esame), i passi non sono mensili ma coincidono con gli
eventi dichiarati alla creazione (es. date delle sessioni). Tra un evento e
l'altro la regola del mese vale per l'albero: ogni ~30 giorni deve essere
raggiungibile almeno un level up o un ramo nuovo.

Adattamento:

- dopo almeno 3 rilevazioni su 3 settimane si stima `T̂` con un fit della sola
  scala temporale della curva;
- smussatura `T_nuovo = T + 0,5·(T̂ − T)`, variazione massima ±30% per ricalcolo;
- ricalcolo a ogni passo raggiunto e a ogni chiusura settimanale;
- i passi raggiunti non si toccano; se il ritmo rallenta **si aggiungono passi**,
  se accelera si avvicinano.

### 6.4 Curve prudenti per tutti

Nessun guardrail per tema. Una sola regola, uguale per ogni modello: **la stima
iniziale `T0` è prudente** (calibrata su un ritmo sostenibile per chiunque) e
solo i dati reali possono accorciarla, al massimo del 30% per ricalcolo. Un
utente veloce arriva prima perché lo dimostra, non perché lo chiede.
Nessun modello prescrive diete, calorie o schede di allenamento.

### 6.5 Creazione

1. Scegli il modello dal catalogo.
2. Partenza: letta dalla task valore se ha già dati, altrimenti chiesta una volta.
3. Arrivo.
4. Anteprima: curva, primi passi, data stimata (con l'avviso che è una stima
   di partenza), albero di task.

Nessuna domanda di profilo o questionario per tipo.

---

## 7. L'albero di task (task seed)

### 7.1 Il meccanismo

Un obiettivo non applica un pack intero. Parte da **una task seed** (spesso
boostata) e le altre task si sbloccano **con i level up**, usando la meccanica
delle task compagne che esiste già (`companionOf`, `companionLevel`):

- ogni task dell'albero ha **upgrade pre-scriptati** come quelle dei pack;
- alcuni upgrade portano con sé una **task supplementare** che nasce come
  compagna della task che sale di livello;
- la compagna resta legata al livello della principale: se la principale scende
  sotto quel livello, il ramo si ritira (comportamento attuale);
- la principale può salire ancora solo se la compagna è in buona salute
  (comportamento attuale).

Ne viene un **albero che cresce con l'obiettivo**, facile da rappresentare in
un'immagine: la radice in basso, un ramo nuovo a ogni level up che lo prevede.

### 7.2 Regole

- **Tutte le task dell'albero sono pre-generate**: nome, criteri, tipo e upgrade
  non si modificano. Si può cambiare solo la finestra oraria.
- **Obiettivo identitario completato** quando tutte le task dell'albero sono
  sbloccate, al **livello massimo** del loro percorso e in **salute piena**
  (ruggine sotto una soglia minima, *tarabile* 0,05).
- **Le task dell'utente non possono diventare task dell'albero**: non hanno
  upgrade pre-definiti. Unica eccezione: se una task dell'utente soddisfa già lo
  stato finale di un ramo, l'obiettivo può riconoscerla come ramo completato.
- Se il ramo richiede un'ancora già presente (es. `wake`), si riusa la task
  esistente come nei pack.

### 7.3 Esempio: "Essere ordinato"

```
Letto rifatto entro 30 min dal risveglio   (seed, check codipendente da wake)
 ├─ LV2 → Niente vestiti per terra la sera (mantenimento)
 │         └─ LV2 → Riordino di 10 minuti (check settimanale)
 └─ LV3 → Scrivania sgombra a fine giornata (check)
```

---

## 8. Pack o seed: valutazione

Abbiamo classificato tutti i gruppi di task progettati finora (i 5 pack in
`lib/data/packs.dart` e gli obiettivi emersi nel brainstorming), chiedendoci se
le task sono varianti graduali o in catena causale di una task radice (seed) o
abitudini indipendenti accostate (pack).

| Gruppo | Task | Relazione | Forma naturale |
|---|---|---|---|
| Parti leggero (`starter`) | acqua, tende, respiri, letto | indipendenti, micro-abitudini | **pack** |
| Ritmo circadiano (`circadian`) | sveglia → luce, melatonina, a letto | catena causale dalla sveglia (`light` dipende già da `wake`) | **seed** (radice: sveglia) |
| Routine mattutina (`morning`) | doccia, colazione, pranzo | doccia e colazione dipendono già da `wake`; i pasti sono varianti graduali | **seed** (radice: colazione, oppure ramo dell'albero circadiano) |
| Allenamento (`training`) | allenamento → reintegro | il reintegro dipende dall'allenamento | **seed** |
| Produttività (`focus`) | ambiente, sessione mattina, sessione pomeriggio | sessioni graduali (ancorate a colazione e pranzo), ambiente di supporto | **seed** (radice: sessione mattina) |
| Ordine | letto, vestiti, scrivania, riordino | stesso dominio, crescita graduale | **seed** |
| Digital detox | telefono fuori camera → social a orari | catena | **seed** |
| Studio | sessione → seconda sessione | varianti graduali | **seed** |
| Astinenze | una task boostata | albero di un solo nodo | **seed** |
| Vita sociale | mantenimenti + check asincroni | stesso dominio | **seed** |
| Risparmio, peso, corsa | task valore + supporti | radice chiara | **seed** |

**Risultato:** 10 gruppi su 11 hanno una forma naturale a seed. L'unico pack
"vero" è `starter`, che però non è un obiettivo: è contenuto di onboarding.

**Raccomandazione: tenere una sola meccanica, la seed**, e implementarla
**estendendo il blueprint dei pack**, non affiancandolo:

- `TaskSeed` e `PackUpgrade` restano;
- si aggiunge a `PackUpgrade` un campo `unlocks` (chiave di un altro seed del
  blueprint, che nasce come compagna);
- un blueprint applica subito solo la radice; il resto arriva con i level up.

I pack esistenti diventano alberi (radici indicate in tabella); `starter` resta
come set di partenza dell'onboarding. Un pack con tutte le task subito è solo un
albero i cui sblocchi sono a livello 0, quindi non serve una seconda meccanica.

---

## 9. Task boostate

Task con una meccanica speciale, assente dal wizard classico.

| Boost | Base | Meccanica |
|---|---|---|
| **Astinenza** | mantenimento | Reward a campana (`_bell`), ruggine sulle ricadute, nessun level up, chiusura = chiusura dell'obiettivo (`abstinenceConcluded`, ~3τ) |
| **Number esponenziale** | number | `RewardCurve.exponential` |
| **Rilevazione** | number settimanale | Registra una misura; punti per averla fatta, non per il valore (5) |
| **Mantenimento a occasione** | mantenimento | Conta solo nei giorni in cui c'è stato il trigger (10) |

**Astinenza come obiettivo.** Si crea solo da un obiettivo "Smettere di…". La
task è di **mantenimento** (intatta = pulita, segnalare = ricaduta), mantiene
campana e ruggine, e la sua chiusura chiude l'obiettivo. Un solo oggetto
contenitore (l'obiettivo) e un solo motore giornaliero (la task).

**Dove si ottengono:** dagli obiettivi del catalogo e, per chi ha il premium,
dall'editor premium (11).

---

## 10. Obiettivi a bassa correlazione: vita sociale

Dalla prova sul campo: durante un'interazione è difficile forzarsi a *fare*
qualcosa (es. "guarda negli occhi 5 volte"), mentre è sostenibile *stare attenti
a non fare* qualcosa ("non bere troppo", "non ridere alle tue battute"). Le
proposte di uscite sono sostenibili come check, ma dipendono da fattori esterni
(vita sociale attuale, disponibilità degli amici).

Quindi gli obiettivi sociali usano solo:

- **mantenimenti** sui comportamenti da evitare durante le interazioni;
- **check asincroni**, fuori dall'interazione (es. "scrivi a una persona che non
  senti da un mese").

**Il buco dei mantenimenti.** Senza trigger un mantenimento si considera
rispettato: chi non esce per un mese li rispetta tutti e la streak cresce.

**Mantenimento a occasione (boostata).** Ibrido tra check e mantenimento:

- l'utente segna **"c'è stata l'occasione"** (un tocco, es. "sono uscito");
- solo in quei giorni la task è valutata: intatta = riuscita, segnalata = mancata;
- **i giorni senza occasione sono neutri**: non contano, non spezzano lo streak,
  non riparano la ruggine;
- lo streak conta le occasioni, non i giorni.

Più task a occasione dello stesso obiettivo condividono lo stesso segnale (si
segna l'uscita una volta sola). Tecnicamente è un'ancora: la seed è il check
"sono uscito", le altre sono codipendenti da quell'ancora con valutazione da
mantenimento.

---

## 11. Wizard ed editor

- **Wizard classico** (`task_wizard.dart`): solo check, number lineare e
  mantenimento. Rimossi astinenza (con lo stage τ) e curva esponenziale.
- **Editor classico** (`task_editor_screen.dart`): non converte una task in boostata.
- **Editor premium**: per chi ha il premium, permette di creare task boostate
  e un obiettivo personalizzato (modello, task valore, valutazione, curva,
  albero). Le task boostate create qui seguono le stesse regole di quelle del catalogo.

---

## 12. Premium

**Limiti del free:** si definiscono per ultimi, prima del lancio vero
(campagna organica). Fino ad allora tutto è sbloccato per i tester.

Funzioni pensate come premium: catalogo completo, obiettivi personalizzati,
editor delle task boostate, benchmark nel dettaglio, storico dei riepiloghi.

**Abbonamento scaduto (proposta):**

- **nulla si cancella** e nessun dato si perde;
- gli obiettivi in corso oltre il limite free **vanno in pausa** (congelati come
  la pausa per inattività: streak, ruggine e scadenze ferme). L'utente sceglie
  quali tenere attivi entro il limite;
- le task boostate di un obiettivo in pausa dormono con lui (`dormantSince`);
- **eccezione: le astinenze in corso continuano fino alla chiusura.** Interrompere
  un percorso di astinenza a metà perché scade un abbonamento è dannoso;
- l'editor premium si blocca; quello che ha già creato resta visibile e
  riattivabile al rinnovo.

---

## 13. Punteggio: ruggine e allineamento

**Com'è oggi** (`sabus_scoring.dart`): il peso della ruggine (`rustWeightOn`, da
×1 a ×2) moltiplica **i punti della task**, sia quelli fatti sia quelli attesi:
entra nella base del giorno, non nel bonus. Separatamente, la ruggine
dell'ambiente mette in pausa una parte del **bonus costanza** (`bonusHealthOn`).
Quindi la ruggine non si mangia il proprio peso.

Unica eccezione: l'**eccedenza delle number** sopra il target è pesata dalla
ruggine ma va nel bonus, dove la ruggine può metterla in pausa. Proposta:
lasciarla così (superare il target su una task non deve compensare le altre
lasciate andare), ed è già il comportamento documentato.

**Bonus di allineamento.** Le task di un obiettivo attivo ricevono un
moltiplicatore sui **propri punti**, come la ruggine: `×1,1` (*tarabile*), non
cumulabile tra obiettivi. Entra nella base, non nel bonus, così il sistema
bonus non diventa più opaco. Non dipende dall'avanzamento della curva.

---

## 14. Benchmark di efficienza delle task

*"Le task dell'albero stanno muovendo l'obiettivo?"*

- **Number:** per ogni task dell'albero, aderenza settimanale confrontata con lo
  scarto della task valore rispetto alla curva. Dopo almeno 4 settimane e 3
  rilevazioni: trainante, neutra, da rivedere, dati insufficienti. Linguaggio
  prudente: è correlazione, non causalità.
- **Identitari:** la task più arrugginita dell'albero e il tempo per sbloccare
  il ramo successivo.

---

## 15. Riepilogo settimanale

Alla prima apertura dopo la chiusura della settimana (domenica). Solo dati osservati.

1. **Obiettivi**: avanzamento rispetto alla curva, prossimo passo e giorni stimati.
2. **Volume della settimana** per ogni task number (km, ore, pagine…), con il
   confronto con la settimana prima e i **record personali** segnalati
   (miglior settimana, miglior giorno, miglior singola occorrenza).
3. **Task**: trainanti e da rivedere, ruggine cresciuta o pulita, level up e rami sbloccati.
4. **Streak** in corso e prossima soglia.
5. **Punti** della settimana rispetto alla precedente.
6. **Badge** ottenuti.
7. **Un suggerimento** solo, l'azione più utile della settimana.

Le settimane in pausa non generano riepilogo.

---

## 16. Congelamento per inattività

**Esiste già** il congelamento per giorno: un giorno senza presenza è neutro.

**Il problema:** chi apre l'app ogni tanto senza usarla rende "presenti" giorni
in cui mantenimenti e astinenze contano come riusciti. Sono dati che non esistono.

**Pausa.** Stato dell'app che congela Core e ambienti insieme.

- **Rilevazione** (*tarabile*): nessun giorno presente per **3 giorni**, oppure
  presenza vuota (negli ultimi 7 giorni registrato meno del 20% delle occorrenze
  di check e number). Soglie da rivalutare con i dati reali.
- **Effetti**, retroattivi dall'inizio del periodo: giorni neutri anche se
  "presenti", streak e ruggine congelati, scadenze dei passi spostate in avanti,
  riepilogo e notifiche fermi (resta un promemoria morbido dopo 7 giorni).
- **Ripresa**: schermata "Bentornato", si riparte dal giorno stesso con i valori
  del congelamento.
- **Pausa manuale** per vacanze o malattia.

---

## 17. Ricompense: solo badge

Niente magazzino, temi sbloccabili o acceleratori per ora: la varietà è esigua e
troppa gamification toglie professionalità.

| Badge | Quando |
|---|---|
| Primo passo | primo passo di un obiettivo |
| Passo N | ogni passo (medaglia per obiettivo che sale di grado) |
| Ramo | ogni ramo sbloccato dell'albero |
| Obiettivo raggiunto | arrivo |
| Pulito | astinenza conclusa |
| Record | record personale di volume settimanale |
| Mantenuto | 90 giorni di mantenimento nella banda |
| Ritorno | passo raggiunto dopo una pausa |

I badge non danno punti, non si perdono mai.

---

## 18. Fine obiettivo e mantenimento

- **Traguardo**: banda di tolleranza attorno all'arrivo (es. ±2%, *tarabile*),
  rilevazioni meno frequenti; fuori banda per 2 rilevazioni di fila → mini
  obiettivo di rientro.
- **Consistenza** (identitari): l'obiettivo resta raggiunto finché le task
  dell'albero restano in buona salute; le task possono passare a `locked`.
- **Astinenza**: la task si chiude come oggi e viene proposto un mantenimento
  classico di sorveglianza.

### 18.1 Archiviare o estendere (issue #48)

Al traguardo l'obiettivo passa a `completed` e l'utente sceglie:

- **Archivia**: va nella collezione degli obiettivi raggiunti (`reached`). Dalla
  collezione si può comunque estendere più tardi.
- **Estendi**: il tratto concluso finisce nello storico (`legs`) e ne parte uno
  nuovo dal valore attuale, con nuove tappe calcolate subito (la durata parte
  da quella del tratto concluso, poi la ricalibrazione settimanale la aggiusta).
  Le task collegate restano, le tappe continuano la numerazione.

**Chi sceglie il nuovo traguardo: entrambi.** L'app suggerisce un traguardo che
chiede lo stesso sforzo del tratto concluso: stessa differenza per le unità
lineari (kg, CFU, €, giorni), stesso rapporto per quelle a raddoppi (durata,
distanza, ripetizioni, sprint), mai oltre il doppio. Se il tratto è durato meno
della metà di quanto prevede l'unità era troppo facile e il suggerimento chiede
1,25 volte lo sforzo (*tarabile*). L'utente può tenerlo o scriverne un altro:

- traguardo uguale o più ambizioso del suggerito → **livello di maestria**: al
  traguardo vale una stella (badge `mastery:<id>:<n>`);
- traguardo più facile → va bene, ma niente stella (badge `goal:<id>:<livello>`).

---

## 19. Catalogo iniziale

| Categoria | Modello | Valutazione | Seed |
|---|---|---|---|
| Studio | Esami superati / crediti | traguardo | Sessione di studio (number, ore) |
| Studio | Studente costante | consistenza (identitario) | Sessione di studio (number, ore) |
| Corsa | Correre X km | traguardo | Corsa (number, km) |
| Corpo | Peso | traguardo | Rilevazione peso (boostata) |
| Soldi | Risparmio | traguardo | Rilevazione saldo (boostata) |
| Sonno | Ritmo circadiano | consistenza | Sveglia (gradini) |
| Ordine | Essere ordinato | consistenza | Letto rifatto |
| Focus | Lavoro profondo | consistenza | Sessione mattina |
| Digital detox | Telefono fuori camera | consistenza | Telefono fuori camera (mantenimento) |
| Vita sociale | Presenza nelle uscite | consistenza | "Sono uscito" + mantenimenti a occasione |
| Smettere | Fumo, alcol, social a letto, generico | consistenza | Astinenza (boostata) |

**Studio: volume, esami o voto?** Applicando la regola 3.1: il volume è input
(come le calorie per il peso), quindi è la task seed, non l'obiettivo. Il valore
è il numero di **esami superati** (o i crediti), registrato a evento. Il **voto**
non è un modello: dipende troppo da fattori esterni per una curva. Chi vuole
lavorare sulla costanza di studio in sé usa l'identitario "Studente costante".

---

## 20. Impatti sul codice esistente

### 20.1 Modelli nuovi

```dart
enum GoalEval { consistency, milestone }      // consistenza (identitari, astinenze) / traguardo (risultati)
enum GoalCurve { linear, saturating, accelerating, sCurve, steps }
enum GoalStatus { active, paused, reached, maintenance, archived }
enum TaskBoost { none, abstinence, exponential, reading, occasion }

class Goal {
  final String id;
  final String templateId;          // modello dal catalogo, o 'custom'
  final String name;
  final GoalEval eval;
  final GoalCurve curve;
  final double start, target;       // V0, V1
  final String? unit;
  final DateTime createdOn;
  final double horizonDays;         // T, ricalcolata
  final String valueTaskId;         // task valore
  final String seedTaskId;          // radice dell'albero
  final List<Milestone> milestones;
  final GoalStatus status;
}
```

### 20.2 Modifiche

- `Task`: campi `goalId` e `boost` (`TaskBoost`). L'albero si ricava da
  `goalId` + `companionOf`.
- `PackUpgrade`: campo `unlocks` (chiave del seed che nasce come compagna).
- `HabitPack.applyPack`: applica solo la radice quando il blueprint è un albero.
- `TaskKind.abstinence`: in prospettiva `maintenance` + `boost: abstinence`;
  nella prima fase alias, per non toccare lo scoring.
- Nuova valutazione per `boost: occasion` in `taskCounts`, `derivedStreak` e
  `foldRust`: giorno senza occasione = neutro.
- `AppData`: `goals`, `badges`, `pauses`, tutti con default vuoti in `fromJson`.
- `wasPresent`: un giorno dentro una pausa è assente.
- Bonus di allineamento: un fattore accanto a `rustWeightOn` in `taskDayEarned`
  e `taskDayExpected`.

### 20.3 Migrazione

- Astinenze esistenti → avvolte in un obiettivo "Astinenza" con stessa data e τ.
- Number esponenziali esistenti → restano tali, con `boost: exponential` e senza obiettivo.
- Pack applicati → restano come sono; solo le nuove applicazioni seguono l'albero.

### 20.4 Schermate

- Tab **Obiettivi** in `shell.dart` tra Abitudini e Trend.
- Dettaglio obiettivo: curva con proiezione, passi, albero, benchmark, badge.
- Catalogo, editor premium, riepilogo settimanale, schermata Bentornato.
- `task_wizard.dart` ed editor: rimozione di astinenza ed esponenziale.
- `notifications.dart`: promemoria della rilevazione, scadenza passo, stop in pausa.
- `l10n/strings.dart`: stringhe in it/en/es/fr.

---

## 21. Fasi di implementazione

1. **Pausa per inattività** (indipendente, utile già al lancio).
2. **Fondamenta**: `Goal`, persistenza, tab Obiettivi, obiettivi number con
   task valore, consistenza e traguardo, passi mensili, curva lineare.
3. **Curve e adattamento.**
4. **Alberi**: `unlocks` sui blueprint, conversione dei pack in alberi,
   identitari.
5. **Task boostate**: astinenza, rilevazione, occasione, esponenziale; wizard
   semplificato; migrazione.
6. **Benchmark e riepilogo settimanale.**
7. **Badge.**
8. **Premium**: editor, limiti, abbonamento scaduto.

---

## 22. Futuro (fuori scope)

Non specificati qui: temi sbloccabili, acceleratori di restauro, chest (solo
guadagnabili, mai acquistabili), crediti e scambio di pack/task tra utenti.

---

## 23. Domande aperte

1. Il check "sono uscito" delle task a occasione: va segnato a mano o può
   coincidere con l'ingresso in un ambiente dedicato (es. "Fuori")?
2. Le date degli eventi (sessioni d'esame) si chiedono alla creazione o si
   aggiungono quando si conoscono?
3. Soglia di "salute piena" per completare un identitario: 0,05 di ruggine è
   abbastanza severa?
4. Il set `starter` resta un pack di onboarding o diventa un albero con sblocchi a livello 0?
