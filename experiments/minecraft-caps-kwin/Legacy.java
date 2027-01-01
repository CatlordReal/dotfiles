import org.lwjgl.input.Keyboard;
import org.lwjgl.opengl.Display;
import org.lwjgl.opengl.DisplayMode;
class Legacy extends Bind {
 public static void main(String[] args)throws Exception{
  guard(); Display.setDisplayMode(new DisplayMode(280,210));Display.create();Keyboard.create();
  long end=System.nanoTime()+4000000000L;
  while(System.nanoTime()<end&&releases==0){
   Display.update();
   while(Keyboard.next())if(Keyboard.getEventKey()==58&&!Keyboard.isRepeatEvent())change(Keyboard.getEventKeyState());
   Thread.sleep(10);
  }
  Display.destroy();end("LWJGL2");
 }
}
