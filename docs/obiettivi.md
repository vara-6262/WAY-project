# Sistema degli Obiettivi — specifica di design

> Stato: **bozza di design**, nessuna implementazione ancora.
> Nasce dal brainstorming del 13/12/2026. Le costanti indicate come *tarabili* sono
> punti di partenza, da regolare con i dati reali come già fatto per ruggine e bonus.

## Indice

1. [Principi](#1-principi)
2. [Terminologia e legame con il codice](#2-terminologia-e-legame-con-il-codice)
3. [Le due famiglie di obiettivi](#3-le-due-famiglie-di-obiettivi)
4. [Obiettivi numerici: curve e passi](#4-obiettivi-numerici-curve-e-passi)
5. [Obiettivi identitari: task firma e streak](#5-obiettivi-identitari-task-firma-e-streak)
6. [Pack obiettivo e task boostate](#6-pack-obiettivo-e-task-boostate)
7. [Wizard semplificato](#7-wizard-semplificato)
8. [Free e premium](#8-free-e-premium)
9. [Legame obiettivo–task e bonus di allineamento](#9-legame-obiettivotask-e-bonus-di-allineamento)
10. [Benchmark di efficienza delle task](#10-benchmark-di-efficienza-delle-task)
11. [Riepilogo settimanale](#11-riepilogo-settimanale)
12. [Congelamento per inattività](#12-congelamento-per-inattività)
13. [Ricompense: solo badge](#13-ricompense-solo-badge)
14. [Fine obiettivo e mantenimento](#14-fine-obiettivo-e-mantenimento)
15. [Impatti sul codice esistente](#15-impatti-sul-codice-esistente)
16. [Fasi di implementazione](#16-fasi-di-implementazione)
17. [Futuro (fuori scope)](#17-futuro-fuori-scope)
18. [Domande aperte](#18-domande-aperte)

---

## 1. Principi

1. **L'app valuta, l'utente agisce.** Niente autovalutazioni ("quanto ti senti
   soddisfatto…"). Un'app che esiste per dare un feedback esterno non può
   chiedere all'utente di darselo da solo. Si usano solo dati osservabili:
   task completate, quantità registrate, misurazioni oggettive (peso, saldo, tempo).
2. **I punti restano sulle task.** Il punteggio è il feedback principale e non si
   manipola. Gli obiettivi non danno né tolgono punti: danno direzione, passi e badge.
3. **Mai punire il rallentamento.** Se il ritmo cala non si tolgono punti: si
   allunga la roadmap e si aggiungono passi.
4. **Ogni passo è raggiungibile entro un mese.** Il prossimo traguardo è sempre vicino.
5. **Niente prescrizioni sulla salute.** Nessun piano alimentare, nessuna scheda di
   allenamento. L'app disegna il percorso dei numeri con guardrail prudenti e
   rimanda a un professionista; le task le sceglie l'utente.
6. **Il wizard resta semplice.** Crea solo task classiche. Le meccaniche speciali
   vivono negli obiettivi, come *task boostate*.

---

## 2. Terminologia e legame con il codice

| Termine | Significato | Dove vive oggi |
|---|---|---|
| Task | Abitudine con livello, criteri, giorni, finestra | `Task` in `lib/models/models.dart` |
| Tipo di task | `complete` (check), `measure` (number), `maintenance`, `abstinence` | `TaskKind` |
| Curva di reward | `linear` / `exponential` per i number | `RewardCurve` |
| Ruggine | Trascuramento [0,1], cresce asintotica, si ripara con la costanza | `Task.rust`, `foldRust` in `sabus_scoring.dart` |
| Core | Task sempre in scope | `AppData.coreIds` |
| Ambiente | Contesto con le sue task (Casa, Studio…) | `Place` |
| Pack | Sistema di task pre-confezionate con upgrade pre-scriptati | `HabitPack`, `TaskSeed`, `PackUpgrade` in `lib/data/packs.dart` |
| Presenza | Giorno in cui l'utente ha interagito; i giorni assenti sono neutri | `AppData.presentDays`, `wasPresent` |
| Dormienza | Task fuori scope: lo streak si congela | `Task.dormantSince` |

Termini nuovi introdotti da questa specifica:

| Termine | Significato |
|---|---|
| **Obiettivo** (`Goal`) | Traguardo con partenza, arrivo e roadmap di passi |
| **Passo** (milestone) | Tappa intermedia della roadmap, raggiungibile entro ~1 mese |
| **Task firma** | Task osservabile che rappresenta un obiettivo identitario |
| **Task boostata** | Task con una meccanica speciale, ottenibile solo da un obiettivo |
| **Pack obiettivo** (`GoalPack`) | Obiettivo pre-confezionato: definizione + task (anche boostate) |
| **Leva** | Task collegata a un obiettivo, che dovrebbe farlo avanzare |
| **Pausa** | Stato dell'app congelata per inattività prolungata |

---

## 3. Le due famiglie di obiettivi

| | **Numerici** (intuitivi) | **Identitari** (ambigui) |
|---|---|---|
| Esempi | Peso, km corsi, risparmi, ore di studio, sveglia | Essere ordinato, avere una routine, vita sociale, focus |
| Cosa si misura | Un numero, da partenza ad arrivo | Streak su task firma |
| Come si creano | Da soli, con 3–4 domande guidate | Da catalogo (pack); manuale solo premium |
| Rischio | Basso: le variabili sono chiare | Alto: l'utente sceglie variabili sbagliate o non osservabili |

La regola di prodotto: **più un obiettivo è ambiguo, meno libertà di creazione
c'è.** Per gli identitari esiste un catalogo ampio (più pack per categoria) e un
solo editor manuale, premium, che obbliga a scegliere task osservabili.

Per gli obiettivi **a bassa correlazione** (vita sociale, relazioni) non c'è un
numero né un comportamento che misuri il risultato. Si misura l'unica cosa
controllabile: **la costanza nel creare occasioni**, con *task di esposizione*
settimanali e una streak in settimane (es. "un'iniziativa a settimana per 12 settimane").

---

## 4. Obiettivi numerici: curve e passi

### 4.1 Dati di partenza

Le uniche informazioni sono:

- **valore di partenza** `V0` (misurato alla creazione);
- **valore di arrivo** `V1`;
- **tipo di curva** (scelto dal tipo di obiettivo o dal profilo, vedi 4.3);
- **ritmo stimato iniziale**: una durata ipotetica `T0` proposta dall'app per quel
  tipo di obiettivo e quella distanza, modificabile dall'utente entro i guardrail.

### 4.2 Fonte del valore

Il valore corrente di un obiettivo numerico arriva da una di due fonti:

1. **Aggregato di una task number collegata** (es. obiettivo "correre 10 km":
   il valore è la miglior distanza o la media mobile della task "Corsa").
2. **Rilevazione periodica**: un dato oggettivo che l'utente inserisce
   (peso, saldo del conto). È una misura, non un'autovalutazione. Frequenza
   proposta: settimanale, con promemoria. Per il peso si usa la **media mobile
   di 7 giorni** se le rilevazioni sono più fitte, per non inseguire il rumore.

### 4.3 Le curve

Tutte le curve sono espresse come frazione di avanzamento `f(u)` in `[0,1]`, con
`u = t / T` il tempo normalizzato sulla durata stimata `T`. Il valore atteso è
`V(t) = V0 + (V1 − V0) · f(t/T)`.

| Curva | Forma `f(u)` | Quando | Esempi |
|---|---|---|---|
| **Lineare** | `u` | Ritmo costante, controllabile | Risparmiatore, ore di studio, pagine lette |
| **Saturante** | `(1 − e^(−k·u)) / (1 − e^(−k))` | Passi grandi all'inizio, piccoli alla fine | Peso, forza nei non principianti, tempi di corsa |
| **Accelerata** | `(e^(k·u) − 1) / (e^k − 1)` | Effetto composto, palla di neve | Investitore, follower, clienti col passaparola, debiti col metodo valanga |
| **A S** | logistica normalizzata `L(u) = 1/(1+e^(−k(u−0.5)))`, riscalata su `[0,1]` | Fase lenta, crescita rapida, plateau | Imprenditore (ricavi), apprendimento di una skill |
| **A gradini** | scalini di ampiezza fissa con plateau di consolidamento | Cambiamenti che vanno assestati | Sveglia anticipata (−30 min per volta), riduzione caffè |

`k` è la "curvatura" (*tarabile*, default 3). Per l'accelerata da investitore la
curva non è generica ma si costruisce dai dati finanziari:

```
V(t) = C0·(1+r)^t + c·((1+r)^t − 1) / r
```

con capitale iniziale `C0`, versamento mensile `c`, rendimento mensile atteso `r`.
L'adattamento (4.5) ricalcola `r` reale invece di `T`.

**Soldi: il profilo sceglie la curva.** "Avere da parte X euro" cambia curva a
seconda di chi lo stabilisce. Alla creazione una domanda sola:

| Profilo | Curva | Passo mensile |
|---|---|---|
| Risparmiatore | Lineare | Costante: la quota accantonata |
| Investitore | Accelerata (interesse composto) | Piccolo all'inizio, poi cresce |
| Imprenditore | A S o a gradini | Fase piatta (o negativa) di investimento, poi crescita, poi plateau. I passi seguono i **ricavi**, non il saldo |

**Il problema delle curve accelerate**: i primi mesi sembrano un fallimento.
Con la regola dei passi mensili si risolve da solo, perché i primi passi sono
piccoli in valore assoluto ma sempre raggiungibili. In più la schermata mostra
la **proiezione** fino all'arrivo, così si vede la rampa che arriverà.

### 4.4 Generazione dei passi

La distanza tra i passi è fissata **nel tempo**, non nel valore.

1. Durata massima di un passo: `H = 30 giorni` (*tarabile*; minimo 14).
2. Numero di passi: `N = ceil(T / H)`.
3. Il passo `i` scade a `t_i = i · T / N` e vale `V(t_i)` sulla curva.
4. Il valore del passo si arrotonda a una granularità leggibile
   (0,5 kg, 50 €, 5 minuti…), definita per tipo di obiettivo.

Così un obiettivo lungo non ha passi enormi: ha più passi.

### 4.5 Adattamento al ritmo reale

L'app non chiede "quanto ci vuoi mettere" una volta per sempre: **stima il ritmo
dai dati** e ricalcola la roadmap.

- Si parte con `T = T0`.
- Dopo almeno **3 rilevazioni su almeno 3 settimane**, si stima `T̂` con un fit ai
  minimi quadrati della sola scala temporale della curva (forma e `k` restano
  fissi; per l'investitore si stima `r`).
- Smussatura: `T_nuovo = T + α·(T̂ − T)`, con `α = 0.5` (*tarabile*), e variazione
  massima del ±30% per ricalcolo, per evitare roadmap che saltano.
- Ricalcolo: al raggiungimento di un passo e alla chiusura di ogni settimana.

Effetti del ricalcolo:

- **I passi già raggiunti non si toccano mai.**
- **Se il ritmo rallenta** (`T` cresce): la durata dei passi resta ≤ 30 giorni,
  quindi si **aggiungono passi**. La data finale si allunga, i passi restano raggiungibili.
- **Se il ritmo accelera** (`T` cala): i passi futuri si avvicinano e se ne tolgono,
  ma senza scendere sotto i guardrail di sicurezza (4.6).
- Un passo mancato non è un fallimento: il passo resta lì e la roadmap si sposta.

### 4.6 Guardrail di sicurezza

Per gli obiettivi che toccano la salute la curva viene **limitata**, qualunque
cosa l'utente chieda. Se `V1` richiede un ritmo oltre il limite, `T0` viene
allungato e l'utente lo vede spiegato.

| Tipo | Guardrail (*tarabile*) |
|---|---|
| Perdita di peso | max 1% del peso corporeo a settimana |
| Aumento di peso | max 0,5% a settimana |
| Sveglia anticipata | gradini di max 30 minuti, plateau di almeno 7 giorni |
| Sonno | non sotto 7 ore come obiettivo |
| Carico in palestra / volume di corsa | max +10% a settimana |
| Digiuno, calorie | **non supportati** come obiettivo numerico |

Ogni obiettivo di salute mostra un avviso fisso: *"WAY ti aiuta a seguire i
numeri, non sostituisce un medico o un professionista."*

### 4.7 Creazione guidata (numerici)

1. Cosa vuoi misurare? (lista di tipi + "altro numero")
2. Da dove parti? (`V0`, con la data della rilevazione)
3. Dove vuoi arrivare? (`V1`)
4. Solo se serve: profilo (soldi), unità, fonte del valore (task collegata o rilevazione).
5. Anteprima: curva, primi passi, data stimata, guardrail applicati.

---

## 5. Obiettivi identitari: task firma e streak

### 5.1 Struttura

Un obiettivo identitario non ha un numero. Ha **2–5 task firma**: comportamenti
osservabili che, se tenuti nel tempo, *sono* l'obiettivo.

Esempio, **"Essere ordinato"**:

| Task firma | Tipo | Target streak |
|---|---|---|
| Letto rifatto entro 30 min dal risveglio | check, codipendente da `wake` | 30 giorni |
| Niente vestiti per terra la sera | mantenimento | 30 giorni |
| Scrivania sgombra a fine giornata | check | 14 → 30 giorni |
| Riordino di 10 minuti | check settimanale | 8 settimane |

### 5.2 Sblocco progressivo

Le task firma **non arrivano tutte insieme**. Si sbloccano una alla volta:

- la prossima si sblocca quando la precedente ha **streak ≥ 7** e **ruggine < 0,2**
  (*tarabili*);
- l'ordine di sblocco è scritto nel pack (dalla più facile alla più identitaria).

È lo stesso principio dei level up: aggiungere carico solo su basi solide.

### 5.3 Streak target e passi

I passi di un identitario sono le soglie di streak: **7, 14, 30, 60 giorni**
(o settimane per le task settimanali). L'obiettivo è raggiunto quando **tutte le
task firma sono attive e hanno raggiunto la streak target contemporaneamente**.
Lo streak è quello esistente (`derivedStreak`): congelato nei giorni assenti e
nella dormienza.

### 5.4 Obiettivi a bassa correlazione

Per vita sociale, relazioni, networking:

- **task di esposizione** settimanali (`DomainPeriod.weekly`), es. "proponi
  un'uscita", "scrivi a una persona che non senti da un mese";
- streak in **settimane** (target tipico 12);
- l'app non giudica l'esito (se l'uscita c'è stata o è andata bene): valuta solo
  la costanza nel creare l'occasione.

### 5.5 Creazione manuale (premium)

Un solo editor guidato per creare un identitario da zero:

- nome dell'identità ("Voglio essere una persona che…");
- 2–5 task firma, ognuna deve superare un **controllo di osservabilità**:
  deve avere un momento (finestra o trigger) e un criterio verificabile con un
  sì/no o un numero. Frasi vaghe ("essere più calmo") sono rifiutate con
  esempi di riformulazione;
- ordine di sblocco e streak target.

---

## 6. Pack obiettivo e task boostate

### 6.1 Cos'è una task boostata

Una task con una **meccanica speciale** che il wizard classico non offre. Si
ottiene **solo** attivando un obiettivo (tipicamente da un pack obiettivo).
Separa nettamente le task classiche (gratuite, semplici) dalle funzioni avanzate.

| Boost | Base | Meccanica |
|---|---|---|
| **Astinenza** | mantenimento | Reward a campana (`_bell`), ruggine sulle ricadute, nessun level up, data di chiusura = chiusura dell'obiettivo |
| **Number esponenziale** | number | `RewardCurve.exponential` (le ultime unità valgono di più) |
| **Su misura** | qualsiasi | Meccaniche specifiche di un pack, aggiunte nel tempo senza toccare il wizard |

### 6.2 Astinenza come obiettivo

L'astinenza è già più simile a un obiettivo che a una task: non ha level up,
segue una curva personalizzata e ha una data di chiusura
(`abstinenceConcluded`: streak ≥ `absEndK · tau`, cioè ~3τ). Quindi:

- **non si crea più dal wizard**; si crea scegliendo un obiettivo "Smettere di…"
  (fumare, social a letto, cibo spazzatura serale, …) o il generico "Astinenza";
- l'obiettivo genera automaticamente **una task di mantenimento boostata**
  (registrazione come mantenimento: intatta = pulita, segnalare = ricaduta);
- si mantengono i due vantaggi della task: il **rinforzo a campana**, utile nella
  fase critica, e la **ruggine**, che limita le ricadute lunghe;
- la roadmap dell'obiettivo coincide con la campana: passi a τ (picco), 2τ, 3τ;
- la **chiusura della task chiude l'obiettivo** (e viceversa), poi si passa al
  mantenimento (sezione 14).

Così non esistono due oggetti per lo stesso concetto: l'obiettivo è il
contenitore, la task boostata è il suo motore giornaliero.

### 6.3 Pack obiettivo

Un `GoalPack` estende l'idea di `HabitPack`: definizione dell'obiettivo + seed
delle task (anche boostate) + ordine di sblocco + upgrade pre-scriptati
(riusando `TaskSeed` e `PackUpgrade`).

Dove si usano:

- **Identitari: sì**, è il caso ideale. Il catalogo è lo strumento contro
  l'ambiguità.
- **Astinenze: sì**, con la task boostata.
- **Numerici di salute: no** contenuti prescrittivi. Il pack, se esiste, contiene
  solo la definizione della curva, i guardrail e task *generiche di supporto*
  (es. "pesati il lunedì"), mai diete o allenamenti.

Catalogo iniziale proposto (identitari e astinenze):

| Categoria | Pack | Tipo |
|---|---|---|
| Ordine | Casa in ordine, Scrivania pulita | identitario |
| Routine | Mattina solida, Sera che chiude la giornata | identitario (si integra con i pack `morning` e `circadian`) |
| Focus | Lavoro profondo, Studio senza distrazioni | identitario (si integra con `focus`) |
| Digital detox | Telefono fuori dalla camera, Social a orari | identitario + astinenza |
| Puntualità | Sempre in anticipo | identitario |
| Vita sociale | Un'iniziativa a settimana, Coltiva i legami | esposizione |
| Smettere | Fumo, Alcol nei giorni feriali, Cibo spazzatura serale, Generico | astinenza boostata |
| Soldi | Risparmiatore, Investitore, Imprenditore | numerico (solo curva, nessun consiglio finanziario) |

Rapporto tra catalogo e creazione: **molti pack per categoria, un solo
obiettivo identitario manuale** (premium). È più facile aggiungere libertà dopo
che toglierla.

### 6.4 Conflitti con i pack esistenti

Le ancore condivise (`anchorKey`, `triggerAnchorKey`) valgono anche per i pack
obiettivo: se un pack obiettivo porta `wake` e l'utente ha già il pack
`circadian`, si riusa la task esistente e la si collega all'obiettivo come leva
o firma, invece di duplicarla.

---

## 7. Wizard semplificato

Il wizard principale (`screens/task_wizard.dart`) crea **solo task classiche**:

- tipi: **check**, **number** (solo lineare), **mantenimento**;
- **rimossa** la scelta "Astinenza" (e lo stage τ collegato);
- **rimossa** la scelta della curva `exponential` per i number;
- lo stesso vale per l'editor (`task_editor_screen.dart`): non si può convertire
  una task classica in astinenza o in esponenziale.

Le task esistenti non cambiano comportamento (vedi migrazione, 15.3).

---

## 8. Free e premium

Proposta (da validare con i limiti già disegnati nelle schermate di paywall):

| | Free | Premium |
|---|---|---|
| Obiettivi attivi | 1 | illimitati |
| Numerici (tutte le curve) | ✓ | ✓ |
| Pack obiettivo identitari | selezione base | catalogo completo |
| Astinenze (task boostata) | 1 attiva | illimitate |
| Number esponenziale | — | ✓ |
| Identitario manuale | — | ✓ (uno per volta) |
| Benchmark di efficienza | sintesi | dettaglio per task |
| Riepilogo settimanale | ✓ | ✓ con storico |

Il manuale è premium anche perché è la funzione più rischiosa: ha senso darla
a utenti più ingaggiati.

---

## 9. Legame obiettivo–task e bonus di allineamento

- Una task può essere collegata a **più obiettivi** come **leva** (numerici) o
  **firma** (identitari).
- Le task collegate a un obiettivo **attivo** ricevono un piccolo **bonus di
  allineamento** sui propri punti: moltiplicatore `×1.1` (*tarabile*), non
  cumulabile tra più obiettivi, soggetto alla ruggine come il resto del bonus.
- Il bonus non dipende dall'avanzamento della curva: se l'obiettivo rallenta, i
  punti della task non cambiano.

---

## 10. Benchmark di efficienza delle task

Domanda a cui risponde: *"Le task che fai stanno muovendo l'obiettivo?"*

**Numerici.** Per ogni leva, settimana per settimana:

- aderenza della task (occorrenze riuscite / previste) e punti;
- scarto dell'obiettivo rispetto alla curva (avanzamento reale − atteso).

Dopo **almeno 4 settimane e 3 rilevazioni** (*tarabili*) si calcola la
correlazione tra aderenza e scarto. Etichette:

| Etichetta | Condizione indicativa |
|---|---|
| **Trainante** | correlazione positiva e aderenza alta |
| **Neutra** | nessuna relazione visibile |
| **Da rivedere** | aderenza alta ma l'obiettivo non si muove |
| **Dati insufficienti** | prima della soglia |

Il linguaggio è prudente ("sembra", "nelle ultime settimane"): è correlazione,
non causalità, e con pochi dati non si mostra nulla.

**Identitari.** Il benchmark è la **ruggine delle task firma** e il tempo per
sbloccare la successiva: la task più arrugginita è il punto debole dell'identità.

---

## 11. Riepilogo settimanale

Una schermata che si apre alla prima apertura dopo la chiusura della settimana
(la domenica, già usata per valutare le task settimanali). Solo dati osservati,
nessuna domanda all'utente.

Contenuto:

1. **Obiettivi**: avanzamento della settimana rispetto alla curva, prossimo passo
   e giorni stimati per raggiungerlo, passi raggiunti.
2. **Task**: trainanti e da rivedere (dal benchmark), task che si sono
   arrugginite o ripulite, level up della settimana.
3. **Streak**: streak firma in corso e prossima soglia (7/14/30/60).
4. **Punti**: totale settimana rispetto alla precedente (dal `ledger`).
5. **Badge** ottenuti.
6. **Un suggerimento** solo: la singola azione più utile per la settimana
   (es. "la task X è la più arrugginita tra le firma di Ordine").

Le settimane in pausa (sezione 12) non generano riepilogo.

---

## 12. Congelamento per inattività

### 12.1 Cosa esiste già

Oggi il congelamento è **per giorno**: un giorno senza presenza
(`wasPresent` falso) è neutro, non conta né spezza lo streak, e lo scoring lo salta.

### 12.2 Il problema

Un utente che si allontana dall'app ma la apre ogni tanto rende "presenti"
giorni in cui non ha usato davvero l'app. In quei giorni:

- le task di **mantenimento** e le **astinenze** contano come riuscite (valore 0 = intatte);
- le streak crescono, la ruggine si ripara, gli obiettivi sembrano avanzare.

Sono dati che non esistono.

### 12.3 La pausa

Uno stato dell'app, **Pausa**, che congela Core e ambienti insieme.

**Rilevazione** (*tarabile*), basta una delle due:

- **assenza**: nessun giorno presente negli ultimi **5 giorni**;
- **presenza vuota**: negli ultimi **7 giorni** presenti, meno del **20%** delle
  occorrenze di task *attive* (check e number, escluse mantenimento e astinenza)
  è stato registrato.

**Effetti**, dal primo giorno del periodo rilevato (retroattivo):

- tutti i giorni del periodo diventano neutri, anche se "presenti";
- streak e ruggine congelati, come la dormienza (`dormantSince`);
- le scadenze dei passi degli obiettivi slittano della durata della pausa;
- il riepilogo settimanale e le notifiche di task si fermano
  (resta un solo promemoria morbido dopo 7 giorni).

**Ripresa**: alla prima apertura dopo una pausa, una schermata "Bentornato":
riassume da quando l'app era ferma e offre di ripartire. Si riparte dal giorno
stesso, con livelli, ruggine e streak al valore del congelamento.

**Pausa manuale**: lo stesso stato si può attivare a mano (vacanza, malattia).

---

## 13. Ricompense: solo badge

Per ora l'unica ricompensa aggiuntiva sono i **badge**. Niente magazzino di
oggetti, niente temi sbloccabili, niente acceleratori: la varietà è ancora
esigua e troppa gamification farebbe perdere professionalità all'app.

Badge proposti:

| Badge | Quando |
|---|---|
| Primo passo | primo passo di un obiettivo raggiunto |
| Passo N | ogni passo raggiunto (una medaglia per obiettivo, che sale di grado) |
| Obiettivo raggiunto | arrivo di un obiettivo |
| Identità 30 / 60 / 100 | streak di tutte le task firma di un obiettivo |
| Pulito | astinenza conclusa |
| Mantenuto | 90 giorni di mantenimento senza uscire dalla banda |
| Ritorno | obiettivo ripreso e passo raggiunto dopo una pausa |

Regole:

- i badge non danno punti e non cambiano il punteggio;
- non si perdono mai;
- sono visibili nel dettaglio obiettivo e in una sezione del profilo.

---

## 14. Fine obiettivo e mantenimento

Raggiunto l'arrivo, l'obiettivo passa in **mantenimento**:

- **numerici**: banda di tolleranza attorno a `V1` (es. ±2% del peso, *tarabile*).
  Le rilevazioni continuano a frequenza ridotta; se il valore esce dalla banda
  per 2 rilevazioni di fila, si propone un mini obiettivo di rientro;
- **identitari**: le task firma restano, con una **streak di conferma** (es. 30
  giorni) sopra la quale l'obiettivo è "consolidato" e le task possono passare a
  `locked`;
- **astinenze**: la task boostata si chiude come oggi (`abstinenceConcluded`) e
  viene proposta una task di mantenimento classica di sorveglianza.

---

## 15. Impatti sul codice esistente

### 15.1 Modelli nuovi

```dart
enum GoalFamily { numeric, identity, abstinence }
enum GoalCurve { linear, saturating, accelerating, sCurve, steps, compound }
enum GoalStatus { active, paused, reached, maintenance, archived }
enum TaskBoost { none, abstinence, exponential }

class Milestone {
  final int index;
  final double? value;      // numerici
  final int? streakTarget;  // identitari
  final DateTime due;
  final DateTime? reachedOn;
}

class Goal {
  final String id;
  final String name;
  final GoalFamily family;
  final GoalCurve? curve;
  final double? start, target;      // V0, V1
  final String? unit;
  final DateTime createdOn;
  final double horizonDays;         // T, ricalcolata
  final double curvature;           // k
  final Map<String, double>? compound; // C0, c, r per l'investitore
  final String? sourceTaskId;       // fonte del valore (task number)
  final Map<String, double> readings; // dataKey -> rilevazione
  final List<Milestone> milestones;
  final List<String> leverTaskIds;
  final List<String> signatureTaskIds; // in ordine di sblocco
  final String? goalPackId;
  final GoalStatus status;
}
```

### 15.2 Modifiche ai modelli esistenti

- `Task`: nuovi campi `goalId` (obiettivo che l'ha generata, per le boostate) e
  `boost` (`TaskBoost`). Le task boostate, come quelle di pack, non si
  convertono di tipo dall'editor.
- `TaskKind.abstinence` → in prospettiva diventa `maintenance` + `boost: abstinence`.
  Nella fase 1 si può tenere l'enum e trattarlo come alias, per non toccare lo
  scoring (`_bell`, `abstinenceConcluded`, fold della ruggine).
- `RewardCurve.exponential` resta nel modello ma è disponibile solo con `boost: exponential`.
- `AppData`: nuovi campi `goals`, `badges`, `pauses` (intervalli di pausa).
  Tutti con default vuoti in `fromJson`, come gli altri campi aggiunti negli
  aggiornamenti, così backup e salvataggi vecchi restano leggibili.
- `wasPresent`: un giorno dentro un intervallo di `pauses` è assente.

### 15.3 Migrazione

- Le **astinenze esistenti** restano attive e vengono avvolte in un obiettivo
  "Astinenza" creato automaticamente, con la stessa data di inizio e la stessa τ.
- I **number esponenziali esistenti** restano esponenziali e ricevono
  `boost: exponential` senza obiettivo (eccezione storica, non conta nei limiti free).

### 15.4 Schermate

- **Nuova tab "Obiettivi"** in `shell.dart`, tra Abitudini e Trend: lista degli
  obiettivi con curva, prossimo passo e stato.
- **Dettaglio obiettivo**: curva con proiezione, passi, rilevazioni, leve/firma,
  benchmark, badge.
- **Creazione**: wizard numerico (4.7), catalogo pack, editor identitario premium.
- **Riepilogo settimanale** e schermata **Bentornato**.
- `task_wizard.dart` e `task_editor_screen.dart`: rimozione di astinenza ed esponenziale.
- `notifications.dart`: promemoria rilevazioni, scadenza passo, stop in pausa.
- `l10n/strings.dart`: nuove stringhe in it/en/es/fr.

---

## 16. Fasi di implementazione

1. **Fondamenta**: modelli `Goal`/`Milestone`, persistenza, tab Obiettivi,
   obiettivi numerici lineari con rilevazione manuale, passi mensili.
2. **Curve e adattamento**: saturante, accelerata, a S, a gradini, investitore;
   ricalcolo del ritmo; guardrail.
3. **Identitari e pack obiettivo**: task firma, sblocco progressivo, catalogo
   iniziale.
4. **Task boostate**: astinenza come obiettivo, esponenziale, migrazione,
   wizard semplificato.
5. **Pausa per inattività** (indipendente dalle altre fasi, si può anticipare).
6. **Benchmark e riepilogo settimanale.**
7. **Badge.**
8. **Premium**: limiti e paywall sugli obiettivi.

---

## 17. Futuro (fuori scope)

Idee emerse, rimandate a quando l'app avrà più varietà di contenuti. Non
specificate qui:

- **temi sbloccabili** come ricompensa;
- **acceleratori di restauro**: ricompense che accelerano la rimozione della
  ruggine solo mentre si è costanti (non la puliscono, non sono pay to win);
- **chest** di ricompense (solo guadagnabili, mai acquistabili: altrimenti
  diventano loot box);
- **crediti e scambio di pack/task tra utenti** (richiede backend e account, e
  moderazione dei contenuti di salute).

---

## 18. Domande aperte

1. Limiti free: 1 obiettivo attivo è compatibile con i limiti su ambienti e
   astinenze già disegnati nel paywall?
2. La fonte del valore per i numerici: si parte solo con la rilevazione manuale,
   o subito anche con l'aggregato di una task number?
3. Il bonus di allineamento (×1.1) entra nella base del giorno o nel bonus
   costanza (dove la ruggine lo può mangiare)?
4. Soglie della pausa (5 giorni di assenza, 20% di registrazioni): da validare sui
   dati reali di chi usa solo mantenimenti.
5. Un obiettivo identitario può riusare task già esistenti dell'utente come firma,
   o le firma nascono sempre dal pack?
