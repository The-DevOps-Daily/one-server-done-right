// Mixed traffic for the notes API: mostly reads, some writes, a few file downloads.
// RATE (requests/s) and DURATION come from the environment.
import http from 'k6/http';
import { check } from 'k6';

const BASE = __ENV.BASE_URL;
const RATE = Number(__ENV.RATE || 50);
const DURATION = __ENV.DURATION || '60s';
const MAX_FILE_ID = Number(__ENV.MAX_FILE_ID || 0);
const AUTH = { Authorization: `Bearer ${__ENV.API_TOKEN}` };

export const options = {
  discardResponseBodies: true,
  scenarios: {
    mixed: {
      executor: 'constant-arrival-rate',
      rate: RATE,
      timeUnit: '1s',
      duration: DURATION,
      preAllocatedVUs: Math.max(20, RATE),
      maxVUs: Math.max(200, RATE * 4),
    },
  },
  summaryTrendStats: ['min', 'med', 'p(90)', 'p(95)', 'p(99)', 'max', 'avg'],
};

export default function () {
  const r = Math.random();
  let res;
  if (r < 0.7) {
    res = http.get(`${BASE}/api/notes?limit=20`, { headers: AUTH, tags: { op: 'list' } });
  } else if (r < 0.85) {
    const id = 1 + Math.floor(Math.random() * 100000);
    res = http.get(`${BASE}/api/notes/${id}`, { headers: AUTH, tags: { op: 'get' } });
  } else if (r < 0.95 || MAX_FILE_ID === 0) {
    res = http.post(
      `${BASE}/api/notes`,
      JSON.stringify({ title: `load ${__VU}-${__ITER}`, body: 'x'.repeat(200) }),
      { headers: { ...AUTH, 'content-type': 'application/json' }, tags: { op: 'create' } },
    );
  } else {
    const id = 1 + Math.floor(Math.random() * MAX_FILE_ID);
    res = http.get(`${BASE}/api/files/${id}`, { headers: AUTH, tags: { op: 'file' } });
  }
  check(res, { 'status < 400': (x) => x.status > 0 && x.status < 400 });
}
