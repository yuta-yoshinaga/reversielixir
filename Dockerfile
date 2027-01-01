FROM elixir:1.19-slim AS builder

# The slim image has no root certificates, and Hex needs them.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
ENV MIX_ENV=prod
COPY mix.exs mix.lock ./
RUN mix local.hex --force && mix local.rebar --force && mix deps.get && mix deps.compile
COPY lib/ ./lib/
RUN mix compile && mix release

FROM debian:trixie-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends libstdc++6 libncurses6 openssl ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --uid 10001 --create-home app
WORKDIR /app
COPY --from=builder --chown=app:app /app/_build/prod/rel/reversielixir/ ./
COPY --chown=app:app public/ ./public/
ENV LANG=C.UTF-8 PORT=8080 RELEASE_DISTRIBUTION=none
EXPOSE 8080
USER app
CMD ["/app/bin/reversielixir", "start"]
