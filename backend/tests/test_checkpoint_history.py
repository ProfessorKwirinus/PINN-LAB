import numpy as np
import pytest
from fastapi.testclient import TestClient
from lab.api import app, checkpoint
from lab.scientific import training_metadata, schema
from lab.physics import SPECS


@pytest.mark.parametrize('model', [*SPECS, 'plate'])
def test_checkpoint_history(model):
    meta = training_metadata(model, checkpoint(model) if model != 'plate' else None)
    loss = np.array(meta['loss'])
    steps = meta['loss_steps']
    assert len(loss) == len(steps) > 1
    assert np.isfinite(loss).all() and (loss >= 0).all()
    assert steps[0] == 1 and steps[-1] == meta['steps']
    assert all(b > a for a,b in zip(steps,steps[1:]))
    assert meta['training_points'] >= meta['steps']


def test_schema_serves_history_before_solving():
    c = TestClient(app)
    models = c.get('/scientific/models').json()
    assert set(models) == {*SPECS, 'plate'}
    for model, value in models.items():
        assert value['defaults'] == schema(model)['defaults']
        assert value['training']['loss_steps'][-1] == value['training']['steps']
