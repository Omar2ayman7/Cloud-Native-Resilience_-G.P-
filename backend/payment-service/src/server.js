import express from 'express';
import { env } from './config/env.js';
import { stripeWebhook } from './controllers/webhookController.js';
import paymentRoutes from './routes/paymentRoutes.js';
import mockPaymentRoutes from './routes/mockPaymentRoutes.js';
import client from 'prom-client';

const app = express();
// --- Prometheus Metrics ---
const register = new client.Registry();
client.collectDefaultMetrics({ register });

const httpRequestsTotal = new client.Counter({
  name: 'http_requests_total',
  help: 'Total number of HTTP requests',
  labelNames: ['method', 'route', 'status_code'],
  registers: [register],
});

const httpRequestDuration = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'Duration of HTTP requests in seconds',
  labelNames: ['method', 'route', 'status_code'],
  buckets: [0.05, 0.1, 0.3, 0.5, 1, 2, 5],
  registers: [register],
});

app.use((req, res, next) => {
  if (req.path === '/metrics') return next();
  const end = httpRequestDuration.startTimer();
  res.on('finish', () => {
    const route = req.route?.path || req.path;
    const labels = { method: req.method, route, status_code: String(res.statusCode) };
    httpRequestsTotal.inc(labels);
    end(labels);
  });
  next();
});

app.get('/metrics', async (_req, res) => {
  res.set('Content-Type', register.contentType);
  res.end(await register.metrics());
});
// --------------------------

app.post('/api/v1/webhooks/stripe', express.raw({ type: 'application/json' }), stripeWebhook);
app.use(express.json({ limit: '1mb' }));
app.use(express.urlencoded({ extended: false }));
app.get('/health', (_req, res) => res.json({ status: 'ok', service: 'payment-service' }));
app.use('/api/v1/orders', paymentRoutes);
app.use('/api/v1/mock-payment', mockPaymentRoutes);

app.use((req, res) => {
  res.status(404).json({ message: `Route not found: ${req.method} ${req.originalUrl}` });
});
app.use((err, _req, res, _next) => {
  console.error(err);
  res.status(err.statusCode || 500).json({ status: 'fail', message: err.message || 'Internal server error' });
});
app.listen(env.port, () => console.log(`Payment Service listening on http://localhost:${env.port}`));
