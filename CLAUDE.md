# mindwendel

A real-time collaborative brainstorming web application built with Elixir and Phoenix LiveView.

## Tech Stack

- **Language**: Elixir 1.17
- **Framework**: Phoenix 1.7.21
- **UI**: Phoenix LiveView (real-time updates)
- **Database**: PostgreSQL
- **Deployment**: Docker & docker-compose

## Project Structure

```
lib/
├── mindwendel/              # Core business logic (contexts)
│   ├── brainstormings.ex    # Brainstorming sessions
│   ├── ideas.ex             # Ideas within brainstormings
│   ├── lanes.ex             # Kanban-style lanes
│   ├── accounts.ex          # User management
│   ├── comments.ex          # Comments on ideas
│   ├── attachments.ex       # File/link attachments
│   └── services/            # S3 storage, vault encryption
├── mindwendel_web/          # Web layer
│   ├── router.ex            # Route definitions
│   ├── live/                # LiveView components
│   └── controllers/         # HTTP controllers
config/                      # Environment configuration
priv/repo/migrations/        # Database migrations
test/                        # Test files
```

## Key Files

- `lib/mindwendel_web/router.ex` - All routes and pipelines
- `lib/mindwendel_web/live/brainstorming_live/show.ex` - Main brainstorming UI
- `lib/mindwendel/brainstormings.ex` - Core brainstorming logic
- `lib/mindwendel/ideas.ex` - Idea CRUD and positioning
- `config/config.exs`, `config/dev.exs`, `config/prod.exs` - Configuration
- `mix.exs` - Dependencies and project settings

## Development Commands

```bash
# Setup database
mix ecto.setup

# Start Phoenix server
mix phx.server

# Run tests
mix test

# Format code
mix format

# Update translations
mix gettext.extract --merge
```

Access at: http://localhost:4000

## Development Flow
Important: After every feature, plase execute the following commands and make sure they pass correctly:
- `mix test`
- `mix credo`
- `mix format`
- `mix gettext.extract --merge`

## Logging and Private Data

Ids of brainstormings grant access to them, and ideas, comments, names and uploads are private.

- Never log ids, user input, AI prompts or AI responses. Log counts, status codes and the kind of error.
- Never log complete objects: no `inspect` of structs, params, requests, responses, exceptions or unknown error reasons. Exception messages and stacktrace arguments can also contain records.
- Describe errors with `Mindwendel.ErrorDescription.describe/2`, also when the reason is only an atom. Do not call `inspect` in log messages.
- Mark schema fields with private content as `redact: true`.
- Check what dependencies log, and check crash reports, not only the `Logger` calls of the app.
- Use obviously fake ids in tests, e.g. `01010101-0101-0101-0101-010101010101`. Never copy ids from logs, databases or conversations.

## Key Concepts

- **Brainstorming**: A session where users collaborate
- **Ideas**: Individual thoughts/items within a brainstorming
- **Lanes**: Kanban-style columns to organize ideas
- **Labels**: Tags/categories for filtering ideas
- **Comments**: Discussion on specific ideas
- **Likes**: Upvoting mechanism for ideas

## Environment Variables
See `.env.default` for complete list.

## Browser Automation

Use `agent-browser` for web automation. Run `agent-browser --help` for all commands.

Core workflow:

1. `agent-browser open <url>` - Navigate to page
2. `agent-browser snapshot -i` - Get interactive elements with refs (@e1, @e2)
3. `agent-browser click @e1` / `fill @e2 "text"` - Interact using refs
4. Re-snapshot after page changes