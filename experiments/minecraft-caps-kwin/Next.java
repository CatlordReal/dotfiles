import org.lwjgl.sdl.SDL_Event;
import static org.lwjgl.sdl.SDLInit.*;
import static org.lwjgl.sdl.SDLVideo.*;
import static org.lwjgl.sdl.SDLEvents.*;
import static org.lwjgl.sdl.SDLScancode.*;
class Next extends Bind {
 public static void main(String[] args)throws Exception{
  guard();if(!SDL_Init(SDL_INIT_VIDEO))throw new IllegalStateException();
  long w=SDL_CreateWindow("Synthetic",280,210,0); if(w==0)throw new IllegalStateException();
  long end=System.nanoTime()+4000000000L;
  try(SDL_Event e=SDL_Event.calloc()){
   while(System.nanoTime()<end&&releases==0){
    while(SDL_PollEvent(e))if((e.type()==SDL_EVENT_KEY_DOWN||e.type()==SDL_EVENT_KEY_UP)&&e.key().scancode()==SDL_SCANCODE_CAPSLOCK&&!e.key().repeat())change(e.type()==SDL_EVENT_KEY_DOWN);
    Thread.sleep(10);
   }
  }
  SDL_DestroyWindow(w);SDL_Quit();end("SDL");
 }
}
