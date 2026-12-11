"""Run without touching the real desktop: python3 -m unittest discover -s tests -v."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
MOCK = r'''
import json, os, pathlib, sys
path=pathlib.Path(os.environ['MOCK_STATE'])
state=json.loads(path.read_text())
tool=pathlib.Path(sys.argv[0]).name
args=sys.argv[1:]
state['calls'].append([tool,*args])
result=0
output=''
if tool=='cmake':
    if os.environ.get('FAIL_BUILD'): result=42
    elif '--build' in args:
        build=pathlib.Path(args[args.index('--build')+1])
        (build/'plasma').mkdir(parents=True,exist_ok=True)
        (build/'plasma/metadata.json').write_text('{}')
        binary=build/'ascii-wallpapers'; binary.write_text('#!/bin/sh\nexit 0\n');binary.chmod(0o755)
elif tool=='systemctl':
    if 'is-active' in args:
        result=0 if 'plasma-workspace.target' in args or state['active'] else 3
    elif 'is-enabled' in args: result=0 if state['enabled'] else 1
    elif 'stop' in args: state['active']=False
    elif 'disable' in args: state['enabled']=False
    elif 'start' in args: state['active']=True
    elif 'enable' in args: state['active']=True;state['enabled']=True
elif tool=='kpackagetool6':
    if '--show' in args: result=0 if state['plugin'] else 1
    elif os.environ.get('FAIL_PLUGIN'): result=17
    else: state['plugin']=True
elif tool=='qdbus6':
    script=args[-1]
    if 'every(' in script: output='true' if state['active'] and state['plugin'] else 'false'
    elif 'JSON.stringify' in script: output=json.dumps([{'id':1,'plugin':'org.kde.image'}])
    else: output='ok'
path.write_text(json.dumps(state))
if output: print(output)
sys.exit(result)
'''


class WallpaperSetup(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        for name in ('cmake', 'c++', 'systemctl', 'systemd-analyze', 'kpackagetool6', 'qdbus6'):
            executable = self.bin / name
            executable.write_text(f'#!{sys.executable}\n' + MOCK)
            executable.chmod(0o755)
        self.source = self.root / 'source with spaces'
        (self.source / 'scripts').mkdir(parents=True)
        (self.source / 'CMakeLists.txt').write_text('# mock source')
        (self.source / 'scripts/install-user-service.sh').write_text(
            '#!/bin/bash\nset -e\nsystemctl --user enable --now ascii-wallpapers.service\n')
        self.rice = self.root / 'rice'
        (self.rice / 'scripts').mkdir(parents=True)
        for name in ('apply-rice.sh', 'setup-wallpaper.sh'):
            shutil.copy2(REPO / 'scripts' / name, self.rice / 'scripts' / name)
        self.state_file = self.root / 'state.json'
        self.state_file.write_text(json.dumps({'active': False, 'enabled': False, 'plugin': False, 'calls': []}))
        self.env = dict(os.environ, HOME=str(self.root), XDG_CONFIG_HOME=str(self.root / 'config'),
                        XDG_STATE_HOME=str(self.root / 'state'), XDG_CACHE_HOME=str(self.root / 'cache'),
                        XDG_CURRENT_DESKTOP='KDE', ASCII_WALLPAPER_SOURCE_DIR=str(self.source),
                        MOCK_STATE=str(self.state_file), PATH=str(self.bin) + os.pathsep + os.environ['PATH'])
        self.config = self.root / 'config/AsciiWallpapers/ascii-wallpapers.conf'

    def run_setup(self, *args, script='setup-wallpaper.sh'):
        return subprocess.run(['bash', str(self.rice / 'scripts' / script), *args], env=self.env,
                              capture_output=True, text=True, timeout=20)

    def state(self):
        return json.loads(self.state_file.read_text())

    def set_state(self, **changes):
        state = self.state()
        state.update(changes)
        self.state_file.write_text(json.dumps(state))

    def test_first_install_defaults_and_service(self):
        result = self.run_setup('--source', str(self.source))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('scene=1', self.config.read_text())
        self.assertIn('palette=1', self.config.read_text())
        self.assertTrue(self.state()['active'])
        self.assertTrue(self.state()['enabled'])
        self.assertTrue(any('--install' in call for call in self.state()['calls']))

    def test_existing_preferences_are_preserved_and_plugin_upgraded(self):
        self.config.parent.mkdir(parents=True)
        original = '[General]\nscene=0\npalette=0\nspeed=0.3\n'
        self.config.write_text(original)
        self.set_state(active=True, enabled=True, plugin=True)
        result = self.run_setup()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.config.read_text(), original)
        self.assertTrue(any('--upgrade' in call for call in self.state()['calls']))
        backups = list((self.root / 'state/kde-plasma-rice/backups').glob('*/ascii-wallpapers.conf'))
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].read_text(), original)

    def test_build_failure_leaves_running_service_untouched(self):
        self.set_state(active=True, enabled=True, plugin=True)
        self.env['FAIL_BUILD'] = '1'
        result = self.run_setup()
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.state()['active'])
        self.assertFalse(any('stop' in call for call in self.state()['calls']))

    def test_plugin_failure_restores_previous_service_state(self):
        self.set_state(active=True, enabled=False, plugin=True)
        self.env['FAIL_PLUGIN'] = '1'
        result = self.run_setup()
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.state()['active'])
        self.assertFalse(self.state()['enabled'])

    def test_wrong_desktop_changes_nothing(self):
        self.env['XDG_CURRENT_DESKTOP'] = 'GNOME'
        self.assertNotEqual(self.run_setup().returncode, 0)
        self.assertEqual(self.state()['calls'], [])

    def test_wallpaper_only_does_not_modify_panels_or_themes(self):
        result = self.run_setup('--wallpaper-only', script='apply-rice.sh')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.state()['active'])
        for call in self.state()['calls']:
            if call[0] == 'qdbus6':
                self.assertNotIn('new Panel', call[-1])
                self.assertNotIn('reconfigure', call)
        self.assertFalse((self.root / '.local/share/plasma/desktoptheme').exists())

    def test_conflicting_options_change_nothing(self):
        result = self.run_setup('--wallpaper-only', '--no-wallpaper', script='apply-rice.sh')
        self.assertEqual(result.returncode, 2)
        self.assertEqual(self.state()['calls'], [])

    def test_panels_do_not_override_wallpaper(self):
        self.assertNotIn('wallpaperPlugin', (REPO / 'scripts/setup-panels.js').read_text())
        self.assertNotIn('SlidePaths', (REPO / 'scripts/setup-panels.js').read_text())
        self.assertTrue((REPO / 'assets/black-hole-login.png').is_file())


if __name__ == '__main__':
    unittest.main()
