jest.mock('./authService', () => ({
  maxAuth: {getAccessToken: jest.fn()},
}));

import {normalizeActivity, SseParser} from './maxApi';

describe('MAX Backend SSE parsing', () => {
  it('keeps partial event data until the next network chunk arrives', () => {
    const parser = new SseParser();
    expect(parser.push('event: text_delta\ndata: {"text":"Hel')).toEqual([]);
    expect(parser.push('lo"}\n\n')).toEqual([
      {name: 'text_delta', data: '{"text":"Hello"}'},
    ]);
  });

  it('flushes the final SSE event when the stream closes without a blank line', () => {
    const parser = new SseParser();
    expect(parser.push('event: text_delta\\ndata: {"text":"Done"}', true)).toEqual([
      {name: 'text_delta', data: '{"text":"Done"}'},
    ]);
  });

  it('maps backend tool progress to a working activity', () => {
    expect(normalizeActivity({filename: 'report.zip', progress: 42}, 'tool_progress')).toEqual({
      kind: 'working',
      label: undefined,
      filename: 'report.zip',
      progress: 42,
    });
  });

  it('recognizes MAX Home connection events', () => {
    expect(normalizeActivity({
      service: 'max_home',
      status: 'connecting',
    }, 'connection_status')).toEqual({
      kind: 'connecting_to_max_home',
      label: undefined,
    });
  });
});
