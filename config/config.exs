# This file is responsible for configuring your application
# and its dependencies with the aid of the Mix.Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :mindwendel,
  ecto_repos: [Mindwendel.Repo]

# Configures the endpoint
config :mindwendel, MindwendelWeb.Endpoint,
  render_errors: [
    formats: [html: MindwendelWeb.ErrorHTML, json: MindwendelWeb.ErrorJSON],
    layout: false
  ],
  url: [
    host: "localhost",
    port: 443,
    scheme: "https"
  ],
  pubsub_server: Mindwendel.PubSub,
  live_view: [signing_salt: "MBwQ4WtK"],
  code_reloader: false

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [
    :request_id
  ]

# Keep secrets out of the logged parameters. "adminSecret" is sent when the LiveView connects.
config :phoenix, :filter_parameters, ["password", "token", "adminSecret", "admin_url_id"]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# ExAws defaults to hackney, which is not a dependency. Retries are reduced so
# a failing upload returns an error before the LiveView push times out.
config :ex_aws,
  http_client: Mindwendel.Services.ExAwsFinchClient,
  retries: [max_attempts: 3, base_backoff_in_ms: 100, max_backoff_in_ms: 1_000]

config :esbuild,
  version: "0.20.2",
  default: [
    args: ~w(
      js/app.js
      --bundle
      --target=es2016
      --outdir=../priv/static/assets
      --external:/images/*
      --loader:.woff=file
      --loader:.woff2=file
    ),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

config :dart_sass,
  version: "1.97.3",
  default: [
    args: ~w(
      scss/app.scss:../priv/static/assets/app.css
      --load-path=node_modules
      --quiet-deps
      --silence-deprecation=import
    ),
    cd: Path.expand("../assets", __DIR__)
  ]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{Mix.env()}.exs"
