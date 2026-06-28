"""ValidateData step of the training pipeline.

First Lambda invoked by the Step Function. It performs a lightweight,
conditional validation of the incoming training request and forwards the
payload (enriched with a validation verdict) to the next step.

Author: beztapok
"""

import json


def lambda_handler(event, context):
    print("Validating data...")
    print(f"Received event: {json.dumps(event)}")

    # Conditional / structural validation logic.
    source = event.get("source", "unknown")
    commit = event.get("commit", "none")

    # A request is considered valid when it declares its source.
    is_valid = source != "unknown"

    result = {
        "step": "validate",
        "valid": is_valid,
        "source": source,
        "commit": commit,
        "message": "Validation passed" if is_valid else "Validation failed: missing source",
    }

    print(f"Validation result: {json.dumps(result)}")
    return result


if __name__ == "__main__":
    # Local smoke test
    sample = {"source": "gitlab-ci", "commit": "abc1234"}
    print(lambda_handler(sample, None))
