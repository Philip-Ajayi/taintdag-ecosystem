FROM golang:1.22-alpine AS cli-builder
WORKDIR /src/cli
COPY cli/ .
RUN go build -o /out/taintctl ./cmd/taintctl

FROM node:20-alpine AS web-builder
WORKDIR /src/web
COPY web/package.json ./
RUN npm install --no-audit --no-fund
COPY web/ .
RUN npm run build

FROM node:20-alpine AS runner
WORKDIR /app
ENV NODE_ENV=production
ENV PORT=3000
ENV HOSTNAME="0.0.0.0"
COPY --from=web-builder /src/web/.next/standalone ./
COPY --from=web-builder /src/web/.next/static ./.next/static
COPY --from=cli-builder /out/taintctl /usr/local/bin/taintctl
EXPOSE 3000
CMD ["sh", "-c", "HOSTNAME=0.0.0.0 exec node server.js"]
