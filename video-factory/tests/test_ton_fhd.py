import os
import tempfile
import unittest
from unittest.mock import patch
from factory_cli import parser, run
from factory_state import State, ROOT, config, FactoryError
from factory_compare import compare

class FullHD(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env=patch.dict(os.environ,FACTORY_HOME=tmp.name)
        env.start()
        self.addCleanup(env.stop)
        self.state=State()
        name='ton-h3-up'
        folder=self.state.project_dir(name)
        folder.mkdir(parents=True,exist_ok=True)
        src=ROOT/'projects'/name
        (folder/'storyboard.json').write_bytes((src/'storyboard.json').read_bytes())
        self.state.start(name,str(src/'graph.json'),'vast')

    def test_require_approval(self):
        for args in ([],['--accept-budget'],['--fhd-budget','3'],['--fhd-budget','nan','--accept-budget']):
            with self.assertRaises(FactoryError):
                run(parser().parse_args(['work','ton-h3-up',*args]),self.state,config())

    def test_no_rental_if_budget_tiny(self):
        with patch('factory_compare.instances',return_value=[]),patch('factory_compare.cli') as cli,patch('factory_compare.launch') as launch,patch('factory_compare.urllib.request.build_opener') as opener:
            import urllib.error
            opener.return_value.open.side_effect=urllib.error.HTTPError('test',302,'',{'Location':'https://example.org/'},None)
            (self.state.private/'ltx-read').write_text('dummy')
            cli.side_effect=[[dict(gpu_name='Test',gpu_ram=48000,cpu_ram=64000,dph_total=.57,inet_down_cost=.001,inet_up_cost=.001)],dict(credit=4),dict(credit=4)]
            with self.assertRaisesRegex(FactoryError,'Budget too low'):
                compare(self.state,'ton-h3-up',.09)
            launch.assert_not_called()
