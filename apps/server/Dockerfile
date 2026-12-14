# Build from the repository root:
#   docker build -f apps/server/Dockerfile -t magic-echo-server .
#   docker run -p 8080:8080 magic-echo-server
FROM ghcr.io/cirruslabs/flutter:3.24.5 AS web
WORKDIR /src
COPY packages packages
COPY apps/client apps/client
RUN cd apps/client && flutter pub get && \
    flutter build web --release --web-renderer canvaskit --pwa-strategy=none

FROM dart:3.5 AS server
WORKDIR /src
COPY packages packages
COPY apps/server apps/server
RUN cd apps/server && dart pub get && dart compile exe bin/server.dart -o /server

FROM debian:bookworm-slim
COPY --from=server /runtime/ /
COPY --from=server /server /app/server
COPY --from=web /src/apps/client/build/web /app/web
ENV PORT=8080 WEB_DIR=/app/web
EXPOSE 8080
CMD ["/app/server"]
