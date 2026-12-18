#ifndef Camera_hpp
#define Camera_hpp

#include <glm/glm.hpp>
#include <glm/gtx/transform.hpp>

namespace gps {
    
    enum MOVE_DIRECTION {MOVE_FORWARD, MOVE_BACKWARD, MOVE_RIGHT, MOVE_LEFT};
    
    class Camera {

    public:
        // constructorul camerei
        Camera(glm::vec3 cameraPosition, glm::vec3 cameraTarget, glm::vec3 cameraUp);
        // matricea view cu glm::lookAt()
        glm::mat4 getViewMatrix();
        // misca camera
        void move(MOVE_DIRECTION direction, float speed);
        // roteste camera
        // yaw - rotatie in jurul axei y
        // pitch - rotatie in jurul axei x
        void rotate(float pitch, float yaw);
        // pozitia camerei
        glm::vec3 getPosition();

    private:
        glm::vec3 cameraPosition;
        glm::vec3 cameraTarget;
        glm::vec3 cameraFrontDirection;
        glm::vec3 cameraRightDirection;
        glm::vec3 cameraUpDirection;
    };    
}

#endif /* Camera_hpp */
