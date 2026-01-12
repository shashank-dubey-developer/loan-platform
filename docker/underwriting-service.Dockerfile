FROM node:18-alpine
WORKDIR /app
COPY package*.json ./
COPY nx.json ./
COPY tsconfig*.json ./
RUN npm ci
COPY . .
RUN npx nx build underwriting-service --prod
EXPOSE 3001
CMD ["node", "dist/apps/underwriting-service/main.js"]
