# CampusVese

CampusVese is a GraysonTech mobile-first campus community app prototype. It is intended to give students one place to share campus updates, ask for help, discover nearby activity, chat, and manage community reports.

The current application is a **React + Vite frontend prototype**. Its screens and interactions run in the browser, and sample application data is persisted in that browser's `localStorage`. Authentication is simulated: there is no real account verification, SMS delivery, backend, or Supabase connection yet.

## GraysonTech product identity

**Product name:** CampusVese  
**Company:** GraysonTech  
**Product category:** Campus social and community platform

CampusVese is distinct from EduVese: EduVese focuses on school management, while CampusVese focuses on student social interaction, campus updates, discovery, messaging, and community participation.

## Project goal

Build a campus-focused social platform where students can:

- Read and filter a campus feed.
- Publish posts under a campus nickname or anonymously.
- Add an optional poll to a post.
- Discover posts by search terms and topics.
- Comment on posts and follow a post author.
- View sample message threads and send local messages.
- Read and filter notifications.
- Edit their local profile preferences and appearance.
- Review sample user reports in a moderation queue.

The original design screens use Stanford and Main Campus sample content. These are prototype examples, not live campus data or an institutional affiliation.

## Current status

### Implemented in the browser

- React single-page application with routes for the main screens.
- Mock sign-in form with `.edu` email format checking and basic phone-number length checking.
- Feed category filters, vote toggles, post creation, and locally stored posts.
- Post detail view, local comments, follow toggle, and local poll choice.
- Search over seeded posts, topic chips, and an empty state.
- Sample chat threads, thread search, message sending, and unread indicators.
- Sample notifications, category filters, and mark-as-read behavior.
- Profile/settings views, nickname editing, notification preference toggle, and light/dark theme toggle.
- Sample moderation reports with Keep, Remove, and Undo actions.
- Responsive layouts intended to work on mobile and desktop-sized screens.

### Not implemented yet

- Real user registration, login, password handling, email verification, or SMS/OTP delivery.
- A backend, database, API, or server-side authorization.
- Synchronization between browsers or devices.
- Real-time messaging, push notifications, nearby discovery, or campus location services.
- Durable user-generated content beyond the current browser's local storage.
- Role-gated moderator/admin access or server-enforced moderation actions.
- Production-ready account deletion, privacy/legal flows, or data export.

The installed Supabase client and `src/lib/supabase.js` are only a connection-ready starting point. The app does not currently call the Supabase client.

## Technology

- React 19
- Vite 8
- React Router 7
- Lucide React icons
- Supabase JavaScript client (installed, not yet integrated)
- Plain CSS
- Oxlint

## Getting started

### Requirements

- Node.js compatible with Vite 8 (Node.js `20.19+` or `22.12+` recommended).
- npm.

### Install and run

From this directory:

```powershell
npm install
npm run dev
```

Vite prints a local development URL, usually `http://localhost:5173/`.

To make the development server available to a phone or another computer on the same network:

```powershell
npm run dev -- --host 0.0.0.0
```

Open the **Network** URL printed by Vite on the phone. Keep the computer and development server running, and connect both devices to the same Wi-Fi/network. If Windows Firewall prompts for access, allow the development server on the private network. Do not expose this prototype to the public internet.

### Production build and preview

```powershell
npm run build
npm run preview
```

The build output is written to `dist/`. `npm run preview` is a local preview server, not a production hosting setup.

### Lint

```powershell
npm run lint
```

## Routes

The app uses React Router. Unknown paths redirect to the feed.

| Route | Screen |
| --- | --- |
| `/` | Main feed |
| `/discover` | Search and discover |
| `/create` | Create post |
| `/post/:id` | Post details and comments |
| `/messages` | Message list and local chat thread |
| `/notifications` | Notifications center |
| `/profile` | Current local profile |
| `/settings` | Profile settings |
| `/moderation` | Mock moderation queue |

## How the app is organized

```text
campusconnect-app/
├── index.html                 # Vite HTML entry point
├── package.json               # Dependencies and npm scripts
├── vite.config.js             # Vite React plugin configuration
├── .env.example               # Placeholder Supabase browser variables
├── supabase/
│   ├── README.md              # Proposed schema, RLS matrix, and preparation notes
│   └── migrations/            # Local SQL migrations; not applied to hosted Supabase
└── src/
    ├── main.jsx               # React root
    ├── App.jsx                # Routes, screens, sample data, interactions
    ├── index.css              # Application layout, components, themes
    ├── App.css                # Unused Vite starter stylesheet
    ├── assets/                # Starter template images and SVGs
    └── lib/
        └── supabase.js        # Optional Supabase client initializer
```

Most screen components currently live in `src/App.jsx`. The shared `useStoredState` helper reads and writes JSON values in `localStorage`; it is a browser-only prototype persistence mechanism, not a service/data-access layer.

### Browser storage

The app currently stores these keys in the browser:

| Key | Data |
| --- | --- |
| `campus-session` | Mock signed-in profile and selected sign-in method |
| `campus-posts` | Seeded and locally created posts, including vote values |
| `campus-comments-<post-id>` | Comments for an individual post |
| `campus-threads` | Sample chats and locally sent messages |
| `campus-notifications` | Sample notifications and read state |
| `campus-reports` | Sample moderation queue and action state |
| `campus-theme` | Selected light or dark appearance |
| `campus-push` | Local notification preference |
| `campus-profile-nickname` | Saved nickname copy |

Storage is isolated to the browser profile and origin used to open the app. It can be removed with the browser's site-data controls. The prototype's Delete Account button currently clears **all local storage for this app origin**; it is not a real account deletion workflow.

## Supabase setup status

`.env.example` contains placeholders for:

```dotenv
VITE_SUPABASE_URL=
VITE_SUPABASE_ANON_KEY=
```

To try the client initializer locally, copy `.env.example` to `.env.local` and provide a Supabase project URL and **publishable/anon key**. Restart Vite after changing environment variables.

Adding these values initializes the exported client in `src/lib/supabase.js`; the screens still do not use it. A proposed initial schema and RLS migration now exist under `supabase/migrations/`, with architecture, policy notes, a function-by-function security review, and a local validation plan in [`supabase/README.md`](./supabase/README.md) and [`supabase/SECURITY_REVIEW.md`](./supabase/SECURITY_REVIEW.md). These files are local preparation only and have **not** been applied to the hosted database. Authentication screens, database calls, storage, and realtime subscriptions remain unimplemented. Never put a Supabase `service_role` key or any other secret in a `VITE_` variable: Vite variables are included in browser code.

## Before production

The following work is required before this can be treated as a real multi-user service:

1. Review the proposed schema and RLS policies; resolve the open decisions documented in [`supabase/README.md`](./supabase/README.md).
2. Validate the migration locally and add automated tests for constraints, campus isolation, anonymous identity, verified membership, polls, messaging, reports, and moderation.
3. Configure Supabase Auth email confirmation and provision verified campuses/domains through a controlled process. Phone/SMS remains deferred.
4. Integrate authentication and campus membership, then replace local-only data mutations incrementally with authorized database operations.
5. Add abuse/rate controls, error/loading states, accessibility checks, security review, monitoring, backups, and a privacy/legal review.
6. Apply any migration to hosted Supabase only after explicit Project Lead approval.

Do not use the prototype's local data, simulated login, or moderation UI as a security boundary.

## Design and source prototype

The original static Stitch screens and image captures are kept in the sibling `stitch_migrated_copy_of_campus/` directory. They are design references; the running React application lives in this directory. The old static HTML screens are not loaded by the React app. Some legacy screen content and technical folder names still use the CampusConnect name and will need to be updated as the rebrand is carried through the implementation.

