import abilityTest from './Ability.test';
import AudioRoutingDemoTest from './FindAndListenAudioInputDevice.test';
import VoIPOutputDeviceDemoTest from './FindAndListenAudioOutputDevice.test';
import MediaInputDeviceDemoTest from './InputDeviceRoutingSwitching.test';
import SessionOutputDeviceDemoTest from './ListenDeviceByAudioSession.test';
import AudioRendererOutputDeviceDemoTest from './OutputDeviceChangePause.test';
import deviceChangeTroubleshootingTest from './DeviceChangeTroubleshooting.test';

export default function testsuite() {
  abilityTest();
  deviceChangeTroubleshootingTest();
  AudioRoutingDemoTest();
  VoIPOutputDeviceDemoTest();
  MediaInputDeviceDemoTest();
  SessionOutputDeviceDemoTest();
  AudioRendererOutputDeviceDemoTest();
}