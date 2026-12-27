FROM node:24-bookworm-slim
WORKDIR /opt/lab/tests/wf0/hybrid
COPY tests/wf0/hybrid/package*.json ./
RUN npm ci --ignore-scripts --omit=dev
COPY sql/ /opt/lab/sql/
COPY tests/wf0/hybrid/*.cjs tests/wf0/hybrid/turns.json tests/wf0/hybrid/panel.html ./
USER node
CMD ["node","server.cjs"]
