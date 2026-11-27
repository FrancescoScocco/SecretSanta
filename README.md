# 🎅 Secret Santa — Il Babbo Natale segreto

Web app mobile-first in italiano, con frontend statico, Supabase e deploy su GitHub Pages. Nessun server da amministrare e nessun pacchetto npm da installare. L'estrazione avviene lato database.

## 1. Configura Supabase (una sola volta)

1. Vai su https://supabase.com/dashboard, accedi anche tramite GitHub, crea un progetto Free. Scegli una regione europea e una password database sicura; conservala privatamente.
2. In **SQL Editor → New query**, incolla tutto `supabase/setup.sql` e premi **Run**. Lo script è per un progetto nuovo; non eseguirlo due volte.
3. In **Authentication → Sign In / Providers → Anonymous Sign-ins**, abilita l'accesso anonimo e salva. I nomi delle sezioni possono variare: cerca “Allow anonymous sign-ins”. Non servono email o social login.
4. In **Connect** o **Project Settings → API Keys**, copia il **Project URL** (`https://...supabase.co`) e la **Publishable key** (`sb_publishable_...`), oppure la legacy `anon` (non `service_role`). Sono pubbliche per design. Non inserire password DB, `sb_secret_...` o `service_role` nel frontend o in GitHub.
5. Esegui anche `supabase/test.sql` in una query separata: verifica il backend e annulla i dati di prova con `rollback`. Se dà errore, non pubblicare fino alla correzione.

Documentazione: [Anonymous sign-ins](https://supabase.com/docs/guides/auth/auth-anonymous) · [API keys](https://supabase.com/docs/guides/getting-started/api-keys).

## 2. Pubblica su GitHub Pages

1. Estrai lo ZIP. Crea un repository **pubblico** su GitHub, ad esempio `secret-santa`. Apri la cartella estratta in VS Code/Cursor. Carica anche la cartella nascosta `.github`.
2. Vai a **Settings → Secrets and variables → Actions → Variables → New repository variable**. Crea:

   | Nome | Valore |
   |---|---|
   | `SUPABASE_URL` | Project URL |
   | `SUPABASE_PUBLISHABLE_KEY` | Publishable key o legacy anon |

3. Vai a **Settings → Pages → Build and deployment → Source** e scegli **GitHub Actions**.
4. Carica il codice nel branch `main`. Da terminale, nella cartella del progetto (repository vuoto):

   ```sh
   git init
   git add .
   git commit -m "Initial Secret Santa"
   git branch -M main
   git remote add origin https://github.com/TUO-USERNAME/secret-santa.git
   git push -u origin main
   ```

5. Nella tab **Actions**, verifica il workflow `Deploy Secret Santa`. Se è partito prima della configurazione, usa **Run workflow**. Apri il link mostrato in **Settings → Pages** (normalmente `https://TUO-USERNAME.github.io/secret-santa/`).

I percorsi sono relativi, la navigazione usa l'hash. Il workflow pubblica solo `dist/`, non gli script SQL. [Guida GitHub Pages](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages).

## 3. Anteprima locale

Serve Node.js 20+ (consigliato 22), senza `npm install`.

```sh
npm run dev
```

Apri http://localhost:5173. Senza Supabase puoi vedere le schermate pubbliche ma non creare gruppi veri. Per collegare il database, inserisci URL e chiave pubblica in `site/config.js` oppure usa le variabili d'ambiente in fase di build. Non serve modificare il file per il deploy GitHub se le variabili sono impostate.

```sh
npm test
npm run build
```

Per verificare la build: PowerShell `$env:SERVE_DIR='dist'; npm run dev`; bash `SERVE_DIR=dist npm run dev`.

## 4. Come si gioca

- Crea il gruppo, scegli budget e data, invita gli amici tramite link/WhatsApp. L'organizzatore partecipa automaticamente.
- Ognuno sceglie nome, avatar, wishlist e regali da evitare. Non servono email/password.
- Ogni persona usa un proprio browser/sessione. Per i test usa profili separati o dispositivi diversi.
- Genera e conserva privatamente il **codice personale di recupero**: il link del gruppo da solo non permette di recuperare un'identità. Il codice è monouso: dopo il recupero generane uno nuovo. La precedente sessione perde l'accesso al gruppo.
- L'organizzatore può rimuovere utenti, cambiare impostazioni ed escludere coppie direzionali prima dell'estrazione. Minimo 3, massimo 50 partecipanti.
- Avvia l'estrazione definitiva. Ognuno apre la busta e vede solo il proprio destinatario e relativa wishlist. Il gruppo mostra solo gli stati di apertura.
- La dashboard si aggiorna ogni 5 secondi in primo piano, salvo durante l'editing. Non serve attivare Realtime.

## 5. Privacy e limiti

- Nessun abbinamento viene scritto nel repository, nel localStorage o nella cache PWA. Solo i token della sessione anonima sono conservati localmente. Il destinatario è mantenuto in memoria e nascosto cambiando pagina o passando in background.
- Tutte le tabelle hanno RLS attiva e privilegi diretti revocati. Solo RPC specifiche espongono dati minimi e verificano `auth.uid()` e il ruolo nel gruppo. La rivelazione non accetta ID di altri partecipanti.
- Vincoli univoci e lock transazionale del gruppo impediscono doppie estrazioni e modifiche concorrenti. Fisher–Yates usa byte casuali crittografici con rejection sampling. Tutte le permutazioni valide sono equiprobabili quando l'estrazione riesce. Le esclusioni sono controllate con matching bipartito; con molti vincoli, il limite di 5.000 tentativi può richiedere di ridurli. Un errore annulla l'estrazione.
- Il proprietario amministrativo del database può comunque leggere tutte le assegnazioni. Non è crittografia end-to-end. Gruppi piccoli o vincoli restrittivi permettono inoltre deduzioni logiche. Non condividere screenshot o codici personali.
- Chiunque abbia il link può vedere nome gruppo, budget e data e iscriversi prima della chiusura, fino a 50 persone. Condividilo solo con gli amici. Le wishlist sono riservate al proprietario e a chi lo ha estratto.
- Supabase consiglia CAPTCHA contro abusi dell'accesso anonimo. Questa versione non lo integra: per gruppi privati controlla consumo e rate limit. Prima di pubblicizzare il sito su larga scala aggiungi CAPTCHA. Piano Free soggetto a quote e possibile pausa per inattività.
- Per eliminare un gruppo dopo Natale, usa SQL Editor: `delete from public.ss_groups where code = 'CODICE_GRUPPO';` (cancellazione definitiva a cascata). Le identità Auth anonime non vengono cancellate automaticamente; puoi rimuoverle dalla dashboard Authentication quando non più in uso.

## 6. Struttura e verifiche

```
site/                    HTML, CSS, JS, PWA (nessuna dipendenza)
  config.js              Configurazione pubblica Supabase
  api.js                 Auth anonima e RPC REST
  app.js                 UI, inviti, dashboard, animazioni
  sw.js                  Cache statica offline, mai i dati segreti
supabase/setup.sql        Tabelle, vincoli, RLS e funzioni RPC
supabase/test.sql         Test di integrazione da eseguire su Supabase
scripts/                 Build e server locale
.github/workflows/        Deploy automatico Pages
tests/                   Test Node del modello di algoritmo
```

I test Node verificano un modello di riferimento dell'algoritmo con 3/5/10/20/50 persone, vincoli e combinazioni impossibili. Non sostituiscono il test SQL reale, che va eseguito nel proprio progetto Supabase. Prima di condividere il link verifica in almeno tre browser separati che ciascuno ottenga un destinatario diverso da sé e che l'organizzatore non possa leggere gli altri. La PWA è predisposta per installazione dove supportata; serve connessione per le operazioni del gruppo.

Scelte: frontend nativo anziché React/TypeScript/Vite (zero pacchetti da installare), polling anziché Realtime, link e codice senza QR code. Gli effetti audio sono sintetizzati localmente, non brani commerciali.

Verifiche effettuate nell'ambiente di generazione: build statica riuscita, controllo sintattico JavaScript e 8 test Node superati. Le prove browser sono state bloccate dalle restrizioni di navigazione dell'ambiente; non è stato possibile eseguire SQL su Supabase reale. Esegui quindi i controlli di integrazione descritti sopra prima dell'uso.
# SecretSanta
# SecretSanta
