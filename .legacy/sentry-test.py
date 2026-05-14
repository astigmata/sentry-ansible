#!/usr/bin/env python3

import requests
import json
import time
import sys
from datetime import datetime

# Configuration
SENTRY_DSN = "http://5d2f215147bf49689623c775c8326c6e@192.168.56.10:9000/2"  # Replace with your DSN
PROJECT_ID = "1"  # Replace with your project ID

def send_sentry_event(dsn, event_data):
    """Send event to Sentry using Store API"""
    # Parse DSN
    if "://" not in dsn:
        print("Invalid DSN format")
        return False
    
    parts = dsn.split("://")[1]
    public_key = parts.split("@")[0]
    host_and_path = parts.split("@")[1]
    host = host_and_path.split("/")[0]
    project_id = host_and_path.split("/")[1]
    
    # Sentry Store API endpoint
    url = f"http://{host}/api/{project_id}/store/"
    
    headers = {
        'Content-Type': 'application/json',
        'X-Sentry-Auth': f'Sentry sentry_version=7, sentry_key={public_key}, sentry_timestamp={int(time.time())}'
    }
    
    try:
        response = requests.post(url, headers=headers, json=event_data, timeout=10)
        if response.status_code == 200:
            print(f"✅ Event sent successfully: {response.text}")
            return True
        else:
            print(f"❌ Failed to send event: {response.status_code} - {response.text}")
            return False
    except Exception as e:
        print(f"❌ Error sending event: {e}")
        return False

def create_test_events():
    """Create different types of test events"""
    timestamp = datetime.utcnow().isoformat() + "Z"
    
    events = [
        {
            "event_id": f"test-error-{int(time.time())}",
            "timestamp": timestamp,
            "level": "error",
            "platform": "python",
            "logger": "test.script",
            "message": {
                "message": "Test error message from script",
                "formatted": "Test error message from script"
            },
            "tags": {
                "environment": "test",
                "source": "test-script"
            },
            "extra": {
                "test_data": "This is a test event",
                "script_version": "1.0"
            }
        },
        {
            "event_id": f"test-warning-{int(time.time())}",
            "timestamp": timestamp,
            "level": "warning",
            "platform": "python",
            "logger": "test.script",
            "message": {
                "message": "Test warning message",
                "formatted": "Test warning message"
            },
            "tags": {
                "environment": "test",
                "type": "warning"
            }
        },
        {
            "event_id": f"test-exception-{int(time.time())}",
            "timestamp": timestamp,
            "level": "error",
            "platform": "python",
            "logger": "test.script",
            "exception": {
                "values": [
                    {
                        "type": "TestException",
                        "value": "This is a test exception",
                        "stacktrace": {
                            "frames": [
                                {
                                    "filename": "test_script.py",
                                    "function": "test_function", 
                                    "lineno": 42,
                                    "context_line": "raise TestException('This is a test exception')"
                                }
                            ]
                        }
                    }
                ]
            },
            "tags": {
                "environment": "test",
                "type": "exception"
            }
        }
    ]
    
    return events

def main():
    print("🚀 Testing Sentry event submission...")
    print(f"DSN: {SENTRY_DSN}")
    print("-" * 50)
    
    # Check if DSN is configured
    if "your-public-key" in SENTRY_DSN:
        print("❌ Please configure your DSN in the script")
        sys.exit(1)
    
    events = create_test_events()
    success_count = 0
    
    for i, event in enumerate(events, 1):
        print(f"\n📤 Sending event {i}/{len(events)}: {event['level']}")
        if send_sentry_event(SENTRY_DSN, event):
            success_count += 1
        time.sleep(1)  # Wait between requests
    
    print("\n" + "=" * 50)
    print(f"✅ Successfully sent: {success_count}/{len(events)} events")
    print("🔍 Check your Sentry dashboard for the events")

if __name__ == "__main__":
    main()
