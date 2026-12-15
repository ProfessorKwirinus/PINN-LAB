import json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
S=ROOT/'frontend'/'scripts'

def test_workspace_embedded():
    main=(S/'Main.gd').read_text()
    inverse=(S/'InverseLab.gd').read_text()
    evidence=(S/'EvidenceLab.gd').read_text()
    assert inverse.startswith('extends Control') and evidence.startswith('extends Control')
    assert 'root.add_child(inverse_lab)' in main and 'root.add_child(evidence_lab)' in main
    assert 'direct_workspace.visible=which=="direct"' in main
    assert 'inverse_lab.call_deferred("open_lab")' in main
    assert 'extends Window' not in inverse and 'extends Window' not in evidence
    assert 'load_saved(false)' in inverse and 'if not solved: return' in inverse
    assert 'generator.hide()' in inverse and 'reveal.set_pressed_no_signal(false)' in inverse
    assert 'scene_world.show_result(d,comparison_select.selected)' in inverse and 'scene_world.preview' in inverse
    assert 'chart_select.item_selected.connect(func(i): show_chart(chart_select.get_item_id(i)))' in inverse
    assert 'graph_select.item_selected.connect(func(i): show_graph(graph_select.get_item_id(i)))' in evidence
    assert 'd.true.' not in inverse

def test_saved_metadata_and_animation():
    for name in ('oscillator','heat','plate'):
        d=json.loads((ROOT/'frontend'/'demo'/'inverse_lab'/f'{name}.json').read_text())
        assert d['settings']['seed']==2026
        if name!='plate':
            assert d['parameter'] not in d['known_params']
            assert sum(d['holdout'])==4
            assert d['methods'][0]['t_dense']==d['methods'][1]['t_dense']
            assert len(d['methods'][0]['dense'])==len(d['methods'][0]['t_dense'])
        else: assert len(d['sensor_xy'])==9 and len(d['pinn_mid'])==21
