FROM public.ecr.aws/docker/library/golang:1.22-bookworm

# 1. Install system utilities and Node.js 20
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    git \
    bash \
    dos2unix \
    ca-certificates && \
    curl -fsSL https://deb.nodesource.com/setup_20.x | bash - && \
    apt-get install -y --no-install-recommends nodejs && \
    rm -rf /var/lib/apt/lists/*

# 2. Clone Gno standard library and install pre-compiled Gno binaries
RUN git clone --depth 1 https://github.com/gnolang/gno.git /opt/gno && \
    curl -fsSL https://raw.githubusercontent.com/gnolang/gno/master/misc/install.sh | bash

ENV GNOROOT="/opt/gno"
ENV PATH="/root/.gno/bin:${PATH}"

WORKDIR /app

# 3. Copy full repository
COPY . .

# 4. Clean Windows CRLF line endings and grant execute permissions
RUN dos2unix start-render.sh scripts/*.sh && \
    chmod +x start-render.sh scripts/*.sh

# 5. Pre-build Next.js app during image construction
WORKDIR /app/web
RUN npm install --no-audit --no-fund
RUN npm run build

WORKDIR /app

EXPOSE 3000 26657

CMD ["./start-render.sh"]
