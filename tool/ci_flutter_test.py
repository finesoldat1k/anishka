#!/usr/bin/env python3
"""Run required native tests and expose individual failures in Actions annotations."""

import json
from pathlib import Path
import shutil
import subprocess
import sys


def annotate(message):
    text = message[:1500].replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A')
    sys.stdout.buffer.write(f'::error::{text}\n'.encode('utf-8'))


def check_report(events):
    suites = {}
    names = {}
    passed = 0
    failed = False
    for line in events:
        event = json.loads(line)
        if event['type'] == 'suite':
            suite = event['suite']
            suites[suite['id']] = Path(suite['path']).name
        elif event['type'] == 'testStart':
            test = event['test']
            names[test['id']] = f"{suites[test['suiteID']]}: {test['name']}"
        elif event['type'] == 'error':
            annotate(f"{names[event['testID']]}: {event['error']}")
            failed = True
        elif event['type'] == 'testDone':
            if event['skipped']:
                annotate(f"Required test skipped: {names[event['testID']]}")
                failed = True
            elif not event['hidden'] and event['result'] == 'success':
                passed += 1
        elif event['type'] == 'done':
            if not passed and not failed:
                annotate('No native tests ran.')
            return event['success'] and passed > 0 and not failed
    annotate('Flutter stopped before completing the native test report.')
    return False


def main():
    flutter = shutil.which('flutter')
    if not flutter:
        raise SystemExit('Flutter executable not found')
    report = Path('build/native-tests.jsonl')
    report.parent.mkdir(exist_ok=True)
    report.unlink(missing_ok=True)
    result = subprocess.run([
        flutter, 'test', '--no-pub', '--reporter=expanded',
        f'--file-reporter=json:{report.as_posix()}', *sys.argv[1:],
    ])
    try:
        with report.open(encoding='utf-8') as events:
            success = check_report(events)
    except (OSError, ValueError) as error:
        annotate(f'Cannot read native test report: {error}')
        success = False
    return result.returncode or int(not success)


if __name__ == '__main__':
    raise SystemExit(main())
