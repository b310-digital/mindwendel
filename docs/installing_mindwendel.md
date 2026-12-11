# Installing and Running mindwendel

We have prepared different installation configurations for you. A postgres database server is the only external dependency needed by mindwendel in order to store all application data.

Below, we provide detailed instructions on how to install and run mindwendel:

- [Running on Docker Compose](#running-on-docker-compose)
- [Running behind a reverse proxy](#running-behind-a-reverse-proxy)
- [Running on Gigalixir](#running-on-gigalixir)
- [Verifying the image SBOM](#verifying-the-image-sbom)

## Running on Docker Compose

When you use [docker compose](https://docs.docker.com/compose/), you will be using one or several `docker-compose.yml` files.

- Add the following snippets to one of your `docker-compose.yml` file or simply use our `docker-compose-prod.yml` file and add your own passwords and configs:

  ```yml
  services:
    # You might already have other docker services listed in your docker-compose file
    # ...

    # Add the following mindwendel service
    mindwendel:
      image: ghcr.io/b310-digital/mindwendel:latest
      environment:
        # Add the address of the database host, so that mindwendel can find the database, e.g. an ip address or a reference to another service in the docker-compose file
        DATABASE_HOST: db

        # Add the port of the database host (default is 5432)
        DATABASE_PORT: 5432

        # Add the database name that mindwendel should use, e.g. in this case we created and named the database `mindwendel_prod`
        DATABASE_NAME: "mindwendel_prod"

        # Add the credentials for the database user that mindwendel should use to access the database
        # NOTE: The database user should have read and write permissions
        DATABASE_USER: "mindwendel_db_user"
        DATABASE_USER_PASSWORD:

        # Secure connection to database, especially in a remote db setup. For non local setups, ssl should be set to true!
        DATABASE_SSL: false

        MW_DEFAULT_LOCALE: en

        # MW Features
        MW_FEATURE_BRAINSTORMING_REMOVAL_AFTER_DAYS: 30
        MW_FEATURE_IDEA_FILE_UPLOAD: true

        # Variables for your s3 file storage
        OBJECT_STORAGE_BUCKET: mindwendel
        # The app reaches rustfs over the internal docker compose network. rustfs does not serve TLS without extra setup,
        # so use "http://" here. Use "https://" only for an external s3 storage that serves TLS.
        OBJECT_STORAGE_SCHEME: "http://"
        OBJECT_STORAGE_HOST: rustfs
        OBJECT_STORAGE_PORT: 9000
        OBJECT_STORAGE_REGION: local
        # Required: must match RUSTFS_ACCESS_KEY / RUSTFS_SECRET_KEY of the rustfs service below. Use a long random password.
        OBJECT_STORAGE_USER: "mindwendel_storage_user"
        OBJECT_STORAGE_PASSWORD:
        # Required: to generate a vault encryption key, you can use either:
        # openssl rand -base64 32
        # OR
        # iex
        # iex> 32 |> :crypto.strong_rand_bytes() |> Base.encode64()
        VAULT_ENCRYPTION_KEY_BASE64:

        # Add a secret key base for mindwendel for encrypting the use session
        # NOTE: There are multiple commands you can use to generate a secret key base. Pick one command you like, e.g.:
        # `date +%s | sha256sum | base64 | head -c 64 ; echo`
        # See https://www.howtogeek.com/howto/30184/10-ways-to-generate-a-random-password-from-the-command-line/
        SECRET_KEY_BASE: "generate_your_own_secret_key_base_and_save_it"

        # Add the url host that points to this mindwendel installation.
        # This is used by mindwendel to generate urls with the right host throughout the app.
        URL_HOST: localhost
        # 80 for http
        URL_PORT: 443
        # http or https
        URL_SCHEME: https

        # This env var defines to what port the phoeinx (cowboy) server should listen to.
        # Given that we are target port is 4000 (see below) it likely that the phoenix server should also listen to this port 4000.
        MW_ENDPOINT_HTTP_PORT: 4000
      ports:
        - "80:4000"
      depends_on:
        - db
        - rustfs

    # If you do not have another postgres database service in this docker-compose, you can add this postgres service.
    # Note: Please use other credentials when using this in production.
    db:
      image: postgres:latest
      # Pass config parameters to the postgres server.
      # Find more information below when you need to generate the ssl-relevant file your self
      # command: -c ssl=on -c ssl_cert_file=/var/lib/postgresql/server.crt -c ssl_key_file=/var/lib/postgresql/server.key
      environment:
        POSTGRES_USER: postgres
        POSTGRES_PASSWORD:
        PGDATA: /var/lib/postgresql/data/pgdata
      restart: always
      ports:
        - "127.0.0.1:5432:5432"
      # This is important for a production setup in order ot presist the mindwendel database even the docker container is stopped and removed
      volumes:
        - pgdata:/var/lib/postgresql/data

    # rustfs acts as an s3 compatible backend for file storage
    rustfs:
      image: rustfs/rustfs:latest
      # No ports are published: mindwendel reaches rustfs over the internal docker compose network.
      # Never publish 9000 (api) or 9001 (console) on all interfaces. If you need access from the host, bind to localhost only:
      # ports:
      #   - "127.0.0.1:9000:9000"
      #   - "127.0.0.1:9001:9001"
      environment:
        # Required: set the same values as OBJECT_STORAGE_USER / OBJECT_STORAGE_PASSWORD above.
        # If left empty, rustfs falls back to the publicly known default credentials rustfsadmin:rustfsadmin.
        RUSTFS_ACCESS_KEY: "mindwendel_storage_user"
        RUSTFS_SECRET_KEY:
        RUSTFS_REGION: local
      volumes:
        - rustfs_data:/data

  volumes:
      # To setup an ssl-enabled postgres server locally, you need to generate a self-signed ssl certificate.
      # See README.md for more information.
      # Mount the ssl_cert_file and ssl_key_file into the docker container.
      # - ./ca/server.crt:/var/lib/postgresql/server.crt
      # - ./ca/server.key:/var/lib/postgresql/server.key
    pgdata:
    rustfs_data:
  ```

- To run mindwendel via Docker Compose, just type

  ```sh
  docker compose up -d
  ```

  Note: `docker-compose-prod.yml` requires the object storage credentials and `VAULT_ENCRYPTION_KEY_BASE64` to be set and refuses to start otherwise, even when `MW_FEATURE_IDEA_FILE_UPLOAD` is `false`.

- To create the storage bucket (only once, after the containers are up):

  rustfs is not reachable from outside the docker compose network, so create the bucket through the running mindwendel container, which already has the storage credentials:

  ```sh
  docker compose exec mindwendel /app/bin/mindwendel rpc 'ExAws.S3.put_bucket("mindwendel", "local") |> ExAws.request!() |> IO.inspect()'
  ```

  When using `docker-compose-prod.yml`, the service is called `app_prod` instead of `mindwendel`. The bucket name and region must match `OBJECT_STORAGE_BUCKET` and `OBJECT_STORAGE_REGION`.

- Upgrading from a MinIO setup: rustfs stores its data in a new docker volume and starts empty. Copy your existing objects (e.g. from `~/minio/data`) into the new `mindwendel` bucket with an s3 client before switching, otherwise existing attachments can no longer be loaded.

- To create the production database (after having created the containers via up):

  First, start the container:

  ```sh
  docker start mindwendel_db_1
  ```

  Then eiher:

  ```sh
  docker exec -it mindwendel_db_1 createuser -rPed mindwendel_db_user --username=postgres
  docker exec -it mindwendel_db_1 createdb mindwendel_prod --username=mindwendel_db_user
  ```

  Or login to the container and do it from there:

  ```sh
  docker exec -it mindwendel_db_1 sh
  su -- postgres
  psql
  postgres=# CREATE USER mindwendel_db_user WITH PASSWORD 'mindwendel_db_user_password';
  postgres=# CREATE DATABASE mindwendel_prod;
  postgres=# GRANT ALL PRIVILEGES ON DATABASE mindwendel_prod TO mindwendel_db_user;
  \q
  exit
  ```

  ...or use any other database client of your choice to create the database!

  After that, adjust the db password in the docker compose file accordingly.

  Note: Adjust the env vars in `docker-compose.yml` according to your preferences.

## Running behind a reverse proxy

Mindwendel can be configured to run behind a reverse proxy with SSL termination. Here's how to set it up:

### Prerequisites

- A reverse proxy server (e.g., Nginx)
- A valid SSL certificate

### SSL Certificate Requirements

Your reverse proxy needs to handle SSL termination with a valid certificate. You can obtain one through:
- Let's Encrypt (recommended)
- Your own Certificate Authority (CA)
- A commercial SSL provider

### Nginx Configuration Example

Here's a basic Nginx configuration template. Adjust the values according to your setup:

```
events {
  worker_connections 1024;
}

http {
	server {
	  listen 80;
	  listen [::]:80;
	
	  server_name mindwendel.domain.tld;
	  return 301 https://$host$request_uri;
	}
	
	server {
	
	  listen 443 ssl;
	  listen [::]:443 ssl;
	
	  server_name mindwendel.domain.tld;
	
	  ssl_certificate /etc/letsencrypt/live/domain.tld/fullchain.pem;
	  ssl_certificate_key /etc/letsencrypt/live/domain.tld/privkey.pem;
	
	  location / {
	      proxy_pass http://mindwendel:4000/;
	      proxy_http_version 1.1;
	      proxy_set_header Host $http_host;
	      proxy_set_header X-Real-IP $remote_addr;
	      proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
	      proxy_set_header X-Forwarded-Proto $scheme;
	      proxy_set_header Upgrade $http_upgrade;
	      proxy_set_header Connection "Upgrade";
	  }
	}
}
```

## Running on Gigalixir

Gigalixir.com is a plattform as a service that fully supports Elixir and Phoenix.

Follow the steps as described in [this guide](https://hexdocs.pm/phoenix/gigalixir.html#content).

Note: Because of the releases.exs, Gigalixir automatically deploys the app as an elixir release. This is why `gigalixir run mix ecto.migrate` will not work. However, the Gigalixir team provides another utility command that helps with the migration `gigalixir ps:migrate`, see https://gigalixir.readthedocs.io/en/latest/database.html#how-to-run-migrations .

## Verifying the image SBOM

Every release attaches a CycloneDX JSON SBOM per platform image, such as
`mindwendel-linux-amd64.cdx.json`, and signs it as an attestation on that
platform image's digest. The attestation is signed by
`.github/workflows/sbom.yml` from the release tag.

The frontend runs as a bundle, so the image build writes the frontend and each
of its runtime dependencies to the CycloneDX file
`/usr/share/mindwendel/mindwendel-frontend.cdx.json` with `pnpm sbom`.
The SBOM lists those packages from there.
`pnpm sbom` writes each author with the email address, such as
`Jane Doe <jane@example.com>`. The build stage runs
`.github/scripts/sbom/strip-emails.jq` on that output, so the shipped file keeps the
names only. The filter removes addresses from every string except links and
package IDs, and exits with an error when one remains, which fails the image
build. The `jq` package exists in the build stage only, not in the production
image.

A release holds no manifest of its Hex packages either, so the image build
writes them to the CycloneDX file
`/usr/share/mindwendel/mindwendel-backend.cdx.json` with the
[`sbom`](https://hex.pm/packages/sbom) package (`mix sbom.cyclonedx`). The
file lists the production dependencies of `mix.lock`, Erlang/OTP and Elixir.
`sbom` is a development dependency, so the build stage runs the task with
`MIX_ENV=dev`, and the release does not contain it. The task runs without
calls to hex.pm and osv.dev, so the file depends on `mix.lock` only. The same
jq filter strips the email addresses.

The SBOM contains the packages of the runtime image, the Hex packages and the
bundled frontend packages. It leaves out development and test dependencies.
The Hex packages include production dependencies that only the build uses,
such as `esbuild` and `dart_sass`. It lists packages only, without the files
of the image, and names `post-build` as its lifecycle phase. A package without
a version keeps the version `UNKNOWN`. The frontend takes `phoenix`,
`phoenix_html` and `phoenix_live_view` from the Hex packages, so the SBOM
lists them as Hex packages only.

Its root component is the application mindwendel, with the release tag as
version, the license `AGPL-3.0-only` and the package URL
`pkg:github/b310-digital/mindwendel@v<version>`. b310 digital is named as
supplier and as author of the SBOM. The platform image and its digest follow
as the first entry of the component list.

The release run fails before signing when an SBOM is not CycloneDX JSON or
lacks one of the `requiredPackages` in `.github/sbom.json`, which names
`ecto_sql` and `bootstrap`. After the upload, the run fails when the release
lacks the SBOM of a built platform.

`.github/workflows/sbom.yml`, `.github/actions/sbom-attest/action.yml` and the
jq filters in `.github/scripts/sbom/` (`set-root-component.jq`,
`strip-emails.jq`) are shared with other b310 and kitsteam repositories and
stay identical across them. The workflow
strips the email addresses a second time with `strip-emails.jq`, and fails
when one remains. `.github/sbom.json` holds the values of this repository:
supplier, license, image and required packages. Only the release workflow
signs SBOMs.

A release on a fork publishes the image without an SBOM and shows a warning,
because the fork's `.github/sbom.json` still names the image and supplier of
this repository. To turn the SBOM on, set `images[].image` to the fork's image
and `supplier` to the fork's supplier. In any other repository, the release
run fails when `.github/sbom.json` does not list the repository's image.

List the platform image digests of a release:

```bash
docker buildx imagetools inspect ghcr.io/b310-digital/mindwendel:<version>
```

Verify the attestation of one platform image. `--source-ref` rejects an
attestation signed from any other ref, such as a branch:

```bash
gh attestation verify oci://ghcr.io/b310-digital/mindwendel@sha256:<platform digest> \
  --repo b310-digital/mindwendel \
  --predicate-type https://cyclonedx.org/bom \
  --signer-workflow b310-digital/mindwendel/.github/workflows/sbom.yml \
  --source-ref refs/tags/v<version>
```

Download the SBOMs of a release and scan one with Grype:

```bash
gh release download v<version> --repo b310-digital/mindwendel --pattern '*.cdx.json'
```

```bash
grype sbom:mindwendel-linux-amd64.cdx.json
```
