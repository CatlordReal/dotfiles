import static org.lwjgl.glfw.GLFW.*;
class Modern extends Bind {
 public static void main(String[] args){
  guard(); if(!glfwInit())throw new IllegalStateException();
  glfwWindowHint(GLFW_CLIENT_API,GLFW_NO_API);
  long w=glfwCreateWindow(280,210,"Synthetic",0,0);
  if(w==0)throw new IllegalStateException();
  glfwSetKeyCallback(w,(win,key,scan,action,mods)->{if(key==GLFW_KEY_CAPS_LOCK&&action!=GLFW_REPEAT)change(action==GLFW_PRESS);});
  double start=glfwGetTime();
  while(glfwGetTime()-start<4 && releases==0)glfwWaitEventsTimeout(.04);
  glfwTerminate();end("GLFW");
 }
}
