"""LogMetrics step of the training pipeline.

Second Lambda invoked by the Step Function (after ValidateData). It logs
conditional training metrics and returns a final pipeline summary.

Author: beztapok
"""

import json


def lambda_handler(event, context):
    print("Logging metrics...")
    print(f"Received event: {json.dumps(event)}")

    # Conditional metrics — in a real pipeline these would come from training.
    metrics = {
        "accuracy": 0.95,
        "loss": 0.07,
        "f1_score": 0.94,
    }

    result = {
        "step": "log_metrics",
        "status": "completed",
        "validated_source": event.get("source", "unknown"),
        "commit": event.get("commit", "none"),
        "metrics": metrics,
    }

    print(f"Metrics logged: {json.dumps(result)}")
    return result


if __name__ == "__main__":
    # Local smoke test
    sample = {"step": "validate", "valid": True, "source": "gitlab-ci", "commit": "abc1234"}
    print(lambda_handler(sample, None))
