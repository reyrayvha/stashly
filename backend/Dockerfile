FROM rust:1-slim-bookworm AS build
WORKDIR /app
COPY Cargo.toml Cargo.lock ./
COPY migrations migrations
COPY src src
RUN cargo build --release --locked --bin stashly-api

FROM debian:bookworm-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /app/target/release/stashly-api /usr/local/bin/stashly-api
# UID/GID 1000 agar secret file milik grup 1000 bisa dibaca; tetap bukan root.
USER 1000:1000
EXPOSE 8080
CMD ["stashly-api"]
