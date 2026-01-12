FROM node:18-alpine
WORKDIR /app
COPY package*.json ./
COPY nx.json ./
COPY tsconfig*.json ./
RUN npm ci
COPY . .
RUN npx nx build notifications-service --prod
EXPOSE 3002
CMD ["node", "dist/apps/notifications-service/main.js"]
