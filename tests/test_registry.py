import math

import pytest

from ai_models.registry import (
    MODEL_BUDGET_MB,
    ON_DEVICE_MODELS,
    total_model_footprint_mb,
    validate_inference_job,
)


def test_all_five_lightweight_models_present():
    assert len(ON_DEVICE_MODELS) == 5


def test_total_footprint_under_85mb():
    assert total_model_footprint_mb() <= 85.0
    assert total_model_footprint_mb() <= MODEL_BUDGET_MB


def test_selection_only_inference_guard():
    m = validate_inference_job("Smart Roto", 3.0)
    assert m.model_name == "MODNet-INT8"
    with pytest.raises(ValueError):
        validate_inference_job("Smart Roto", 15.0)


def test_unknown_feature_rejected():
    with pytest.raises(ValueError):
        validate_inference_job("Time Travel", 2.0)


@pytest.mark.parametrize("bad", [0.0, 0.49, 5.01, -1.0, math.nan, math.inf])
def test_duration_boundaries_rejected(bad):
    with pytest.raises(ValueError):
        validate_inference_job("AI Foley", bad)


@pytest.mark.parametrize("good", [0.5, 5.0, 2.75])
def test_duration_boundaries_accepted(good):
    assert validate_inference_job("AI Foley", good).feature == "AI Foley"
