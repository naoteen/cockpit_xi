"""Test a local OpenAI-compatible server without installing dependencies."""
import argparse
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--url', default='http://127.0.0.1:1234/v1')
    parser.add_argument('--model', help='Model ID; defaults to first server-listed model')
    parser.add_argument('--timeout', type=float, default=60)
    args = parser.parse_args()
    parsed = urllib.parse.urlsplit(args.url)
    if parsed.scheme != 'http' or parsed.hostname not in ('127.0.0.1', 'localhost', '::1'):
        parser.error('Only local HTTP endpoints are supported')
    headers = {'Content-Type': 'application/json'}
    token = os.environ.get('LOCAL_LLM_API_KEY')
    if token:
        headers['Authorization'] = 'Bearer ' + token

    def request(path, data=None):
        body = None if data is None else json.dumps(data).encode('utf-8')
        req = urllib.request.Request(args.url.rstrip('/') + path, data=body, headers=headers)
        with urllib.request.urlopen(req, timeout=args.timeout) as response:
            return json.load(response)

    models = request('/models').get('data', [])
    print('Server reachable; listed models:', len(models), flush=True)
    model = args.model or (models[0].get('id') if models else None)
    if not model:
        raise RuntimeError('No model listed; load one in LM Studio or specify --model')
    print('Model:', model, flush=True)
    result = request('/chat/completions', {
        'model': model, 'messages': [{'role': 'user', 'content': 'Reply with OK.'}],
        'max_tokens': 64, 'temperature': 0,
    })
    message = result['choices'][0]['message'].get('content')
    if not isinstance(message, str) or not message.strip():
        raise RuntimeError('No text returned by model')
    print('Inference response:', message.strip())


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, KeyError, IndexError, RuntimeError) as exc:
        print(f'Local LLM check failed: {exc}', file=sys.stderr)
        sys.exit(1)
