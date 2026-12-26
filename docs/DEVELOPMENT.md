# Development workflow

Use separate task branches and scope changes to web/ or mobile/. Review shared changes together before merging. Keep generated files out of the other app's directory. Each app owns its package configuration.

## Validation

From web/ run `npm.cmd --prefix ../backend test`. The tests simulate provider requests. Start the server and check the home page, sign-in page and /api/health. A live Call Me submission can use paid services.

## Migration inventory

- public/ became web/ with index.html, signin.html, script.js and style.css unchanged.
- server.js, server.test.js, conversation.js, registrations.js, package.json, package-lock.json and .env.example moved to backend/.
- Local .env, registrations.sqlite and node_modules/ moved alongside the backend. They remain ignored.
- server.js resolves web/ and .env relative to its own location. Root .gitignore now covers both clients.
- mobile/.gitkeep reserves the mobile folder. The root, backend and web README files and docs/ were added for coordination.
