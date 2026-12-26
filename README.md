# Dharti Rental

| Path | Owner and purpose |
| --- | --- |
| [web/](web/README.md) | Web developer. Static HTML, CSS and browser JavaScript |
| mobile/ | Mobile developer. Add the app, its manifest, lockfiles and build settings here |
| [backend/](backend/README.md) | Shared Express server, registration storage and voice integrations |
| [docs/](docs/DEVELOPMENT.md) | Shared development workflow and [API contract](docs/API.md) |
| .gitignore | Shared exclusions for secrets, local data and generated output |

## Run the website

Use Node.js 24 with npm. The static website needs no separate dependency installation or build. Express serves both the pages and API. On a new checkout, run these PowerShell commands from the project root.

```powershell
cd web
npm.cmd --prefix ../backend ci
if (!(Test-Path ../backend/.env)) { Copy-Item ../backend/.env.example ../backend/.env }
npm.cmd --prefix ../backend start
```

Open http://127.0.0.1:3000. On later starts, run just the last command from web/. Stop the server with Ctrl+C. Configure [voice services](backend/README.md) before testing calls.

## Working together

- Start each task from the agreed current base branch. Use separate feature branches for web and mobile work.
- Keep app dependencies, lockfiles, tests and build output in the owning folder. The mobile developer can remove mobile/.gitkeep once the first mobile files are tracked.
- Stage only the files for your task. Review the staged diff before opening a pull request.
- Coordinate backend and API changes with both developers. Keep compatible API changes in a separate review and update docs/API.md with the change.
- Put app-specific instructions in the owning directory. Coordinate root README and ignore-rule edits.
- Never commit .env, credentials, registration data or installed dependencies.

See [development notes](docs/DEVELOPMENT.md) for checks and migration details.
