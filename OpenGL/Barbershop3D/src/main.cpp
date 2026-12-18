#if defined (__APPLE__)
    #define GLFW_INCLUDE_GLCOREARB
    #define GL_SILENCE_DEPRECATION
#else
    #define GLEW_STATIC
    #include <GL/glew.h>
#endif

#include <GLFW/glfw3.h>

#include <glm/glm.hpp> // functiile de baza glm
#include <glm/gtc/matrix_transform.hpp> // pentru matricele de transformare (translate, rotate, scale)
#include <glm/gtc/matrix_inverse.hpp> // pentru matrici inverse
#include <glm/gtc/type_ptr.hpp> // pentru value_ptr (trimitere la shader)

#include "Window.h"
#include "Shader.hpp"
#include "Camera.hpp"
#include "Model3D.hpp"

#include <iostream>
#include <cstdlib>

// fereastra
gps::Window myWindow;

// matrici
glm::mat4 model;
glm::mat4 view;
glm::mat4 projection;
glm::mat3 normalMatrix;

// lumini
glm::vec3 lightDir;
glm::vec3 lightColor;
glm::vec3 pointLightPos;
glm::vec3 pointLightColor;
glm::vec3 spotLightPos;
glm::vec3 spotLightDir;
glm::vec3 spotLightColor;
bool dirLightOn = true;
bool pointLightOn = true;
bool spotLightOn = true;

// locatiile uniformelor din shader
GLint modelLoc;
GLint viewLoc;
GLint projectionLoc;
GLint normalMatrixLoc;
GLint lightDirLoc;
GLint lightColorLoc;
GLint pointLightPosLoc;
GLint pointLightColorLoc;
GLint dirLightOnLoc;
GLint pointLightOnLoc;
GLint spotLightPosLoc;
GLint spotLightDirLoc;
GLint spotLightColorLoc;
GLint spotLightOnLoc;
GLint fogOnLoc;
GLint flatShadingLoc;

// camera
gps::Camera myCamera(
    glm::vec3(0.0f, 1.6f, 3.0f),
    glm::vec3(0.0f, 1.6f, -2.0f),
    glm::vec3(0.0f, 1.0f, 0.0f));

GLfloat cameraSpeed = 0.05f;

GLboolean pressedKeys[1024];

// mouse
float lastX = 512.0f;
float lastY = 384.0f;
float yaw = -90.0f;
float pitch = 0.0f;
bool firstMouse = true;

// modele
gps::Model3D room;
gps::Model3D table;
gps::Model3D mirrorFrame;
gps::Model3D mirrorGlass;
gps::Model3D chair;
gps::Model3D trimmer;
gps::Model3D pole;
gps::Model3D poleBracket;
gps::Model3D hairStrand;

// animatii
GLfloat chairAngle = 0.0f;   // Q / E
GLfloat chairHeight = 0.0f;  // Z / X
GLfloat poleAngle = 0.0f;    // stalpul se roteste mereu

// particule de par: acelasi model mic desenat de mai multe ori
const int NR_HAIRS = 60;
struct HairParticle {
    glm::vec3 position;
    float speed;      // viteza de cadere, creste la fiecare cadru
    float angle;      // rotatie aleatoare pe Y
};
HairParticle hairs[NR_HAIRS];
bool hairVisible = false;

// animatia de prezentare
bool presentation = false;
float presentationAngle = 0.0f;

// optiuni de vizualizare
bool fogOn = false;
bool flatShading = false;

// shadere
gps::Shader myBasicShader;
gps::Shader depthMapShader;

// umbre
GLuint shadowMapFBO;
GLuint depthMapTexture;
const unsigned int SHADOW_WIDTH = 2048;
const unsigned int SHADOW_HEIGHT = 2048;

// cutii pentru coliziuni (colt minim si colt maxim)
struct BoundingBox {
    glm::vec3 min;
    glm::vec3 max;
};
BoundingBox obstacles[5] = {
    { glm::vec3(-1.6f, 0.0f, -4.9f), glm::vec3(1.6f, 3.1f, -3.9f) },    // postul 1 (masa + oglinda)
    { glm::vec3(1.6f, 0.0f, -4.9f), glm::vec3(4.8f, 3.1f, -3.9f) },     // postul 2 (masa + oglinda)
    { glm::vec3(-0.8f, 0.0f, -3.0f), glm::vec3(0.8f, 2.6f, -1.4f) },    // scaunul 1
    { glm::vec3(2.5f, 0.0f, -3.6f), glm::vec3(3.9f, 2.6f, -1.4f) },     // scaunul 2
    { glm::vec3(-4.0f, 1.2f, -7.0f), glm::vec3(-3.0f, 3.9f, -5.6f) }    // stalpul
};

GLenum glCheckError_(const char *file, int line)
{
	GLenum errorCode;
	while ((errorCode = glGetError()) != GL_NO_ERROR) {
		std::string error;
		switch (errorCode) {
            case GL_INVALID_ENUM:
                error = "INVALID_ENUM";
                break;
            case GL_INVALID_VALUE:
                error = "INVALID_VALUE";
                break;
            case GL_INVALID_OPERATION:
                error = "INVALID_OPERATION";
                break;
            case GL_OUT_OF_MEMORY:
                error = "OUT_OF_MEMORY";
                break;
            case GL_INVALID_FRAMEBUFFER_OPERATION:
                error = "INVALID_FRAMEBUFFER_OPERATION";
                break;
        }
		std::cout << error << " | " << file << " (" << line << ")" << std::endl;
	}
	return errorCode;
}
#define glCheckError() glCheckError_(__FILE__, __LINE__)

void windowResizeCallback(GLFWwindow* window, int width, int height) {
	fprintf(stdout, "Window resized! New width: %d , and height: %d\n", width, height);

    if (width == 0 || height == 0)
        return;

    WindowDimensions dim;
    glfwGetFramebufferSize(window, &dim.width, &dim.height);
    myWindow.setWindowDimensions(dim);
    glViewport(0, 0, dim.width, dim.height);

    // refac matricea de proiectie pentru noua dimensiune
    projection = glm::perspective(glm::radians(45.0f), (float)dim.width / (float)dim.height, 0.1f, 50.0f);
    myBasicShader.useShaderProgram();
    glUniformMatrix4fv(projectionLoc, 1, GL_FALSE, glm::value_ptr(projection));
}

// numar aleator intre min si max
float randomFloat(float min, float max) {
    return min + (max - min) * ((float)rand() / RAND_MAX);
}

// pune firele de par in locuri aleatoare in jurul capului (deasupra scaunului 1)
void spawnHairs() {
    for (int i = 0; i < NR_HAIRS; i++) {
        float a = randomFloat(0.0f, 360.0f);
        float r = randomFloat(0.6f, 0.9f);   // pe un cerc in jurul scaunului, ca sa nu cada pe scaun
        hairs[i].position = glm::vec3(r * cos(glm::radians(a)), randomFloat(1.4f, 1.8f), -2.2f + r * sin(glm::radians(a)));
        hairs[i].speed = 0.0f;
        hairs[i].angle = randomFloat(0.0f, 360.0f);
    }
    hairVisible = true;
}

// firele cad, viteza creste (gravitatie) si se opresc pe podea
void updateHairs() {
    for (int i = 0; i < NR_HAIRS; i++) {
        if (hairs[i].position.y > 0.005f) {
            hairs[i].speed += 0.0005f;
            hairs[i].position.y -= hairs[i].speed;
            if (hairs[i].position.y < 0.005f)
                hairs[i].position.y = 0.005f;
        }
    }
}

void keyboardCallback(GLFWwindow* window, int key, int scancode, int action, int mode) {
	if (key == GLFW_KEY_ESCAPE && action == GLFW_PRESS) {
        glfwSetWindowShouldClose(window, GL_TRUE);
    }

    if (action == GLFW_PRESS) {
        // moduri de vizualizare
        if (key == GLFW_KEY_1) {
            glPolygonMode(GL_FRONT_AND_BACK, GL_FILL);
        }
        if (key == GLFW_KEY_2) {
            glPolygonMode(GL_FRONT_AND_BACK, GL_LINE);
        }
        if (key == GLFW_KEY_3) {
            glPolygonMode(GL_FRONT_AND_BACK, GL_POINT);
            glPointSize(3.0f);
        }
        if (key == GLFW_KEY_4) {
            flatShading = !flatShading;
        }
        // lumini si ceata
        if (key == GLFW_KEY_K) {
            dirLightOn = !dirLightOn;
        }
        if (key == GLFW_KEY_L) {
            pointLightOn = !pointLightOn;
        }
        if (key == GLFW_KEY_J) {
            spotLightOn = !spotLightOn;
        }
        // tuns: cad fire de par in jurul scaunului 1
        if (key == GLFW_KEY_H) {
            spawnHairs();
        }
        if (key == GLFW_KEY_F) {
            fogOn = !fogOn;
        }
        // animatia de prezentare
        if (key == GLFW_KEY_C) {
            presentation = !presentation;
            presentationAngle = 0.0f;
            firstMouse = true;
        }
    }

	if (key >= 0 && key < 1024) {
        if (action == GLFW_PRESS) {
            pressedKeys[key] = true;
        } else if (action == GLFW_RELEASE) {
            pressedKeys[key] = false;
        }
    }
}

void mouseCallback(GLFWwindow* window, double xpos, double ypos) {
    if (presentation)
        return;

    if (firstMouse) {
        lastX = (float)xpos;
        lastY = (float)ypos;
        firstMouse = false;
    }

    float xoffset = (float)xpos - lastX;
    float yoffset = lastY - (float)ypos;
    lastX = (float)xpos;
    lastY = (float)ypos;

    float sensitivity = 0.1f;
    yaw += xoffset * sensitivity;
    pitch += yoffset * sensitivity;

    if (pitch > 89.0f)
        pitch = 89.0f;
    if (pitch < -89.0f)
        pitch = -89.0f;

    myCamera.rotate(pitch, yaw);
}

// true daca camera iese din camera sau intra intr-un obiect
bool checkCollision(glm::vec3 pos) {
    // peretii, podeaua si tavanul
    if (pos.x < -6.7f || pos.x > 6.7f || pos.z < -6.7f || pos.z > 6.7f || pos.y < 0.5f || pos.y > 4.2f)
        return true;

    // obiectele (cutiile sunt putin mai mari ca sa nu intre camera in ele)
    float margin = 0.3f;
    for (int i = 0; i < 5; i++) {
        if (pos.x > obstacles[i].min.x - margin && pos.x < obstacles[i].max.x + margin &&
            pos.y > obstacles[i].min.y - margin && pos.y < obstacles[i].max.y + margin &&
            pos.z > obstacles[i].min.z - margin && pos.z < obstacles[i].max.z + margin)
            return true;
    }
    return false;
}

void processMovement() {
    if (!presentation) {
        // daca loveste ceva, camera se intoarce inapoi
        if (pressedKeys[GLFW_KEY_W]) {
            myCamera.move(gps::MOVE_FORWARD, cameraSpeed);
            if (checkCollision(myCamera.getPosition()))
                myCamera.move(gps::MOVE_BACKWARD, cameraSpeed);
        }

        if (pressedKeys[GLFW_KEY_S]) {
            myCamera.move(gps::MOVE_BACKWARD, cameraSpeed);
            if (checkCollision(myCamera.getPosition()))
                myCamera.move(gps::MOVE_FORWARD, cameraSpeed);
        }

        if (pressedKeys[GLFW_KEY_A]) {
            myCamera.move(gps::MOVE_LEFT, cameraSpeed);
            if (checkCollision(myCamera.getPosition()))
                myCamera.move(gps::MOVE_RIGHT, cameraSpeed);
        }

        if (pressedKeys[GLFW_KEY_D]) {
            myCamera.move(gps::MOVE_RIGHT, cameraSpeed);
            if (checkCollision(myCamera.getPosition()))
                myCamera.move(gps::MOVE_LEFT, cameraSpeed);
        }
    }

    // rotesc scaunul
    if (pressedKeys[GLFW_KEY_Q]) {
        chairAngle -= 1.0f;
    }
    if (pressedKeys[GLFW_KEY_E]) {
        chairAngle += 1.0f;
    }

    // ridic / cobor scaunul
    if (pressedKeys[GLFW_KEY_Z]) {
        chairHeight += 0.005f;
        if (chairHeight > 0.3f)
            chairHeight = 0.3f;
    }
    if (pressedKeys[GLFW_KEY_X]) {
        chairHeight -= 0.005f;
        if (chairHeight < 0.0f)
            chairHeight = 0.0f;
    }
}

void initOpenGLWindow() {
    myWindow.Create(1024, 768, "Barbershop");
}

void setWindowCallbacks() {
	glfwSetWindowSizeCallback(myWindow.getWindow(), windowResizeCallback);
    glfwSetKeyCallback(myWindow.getWindow(), keyboardCallback);
    glfwSetCursorPosCallback(myWindow.getWindow(), mouseCallback);
    glfwSetInputMode(myWindow.getWindow(), GLFW_CURSOR, GLFW_CURSOR_DISABLED);
}

void initOpenGLState() {
	glClearColor(0.7f, 0.7f, 0.7f, 1.0f);
	glViewport(0, 0, myWindow.getWindowDimensions().width, myWindow.getWindowDimensions().height);
    glEnable(GL_FRAMEBUFFER_SRGB);
	glEnable(GL_DEPTH_TEST); // test de adancime
	glDepthFunc(GL_LESS); // valoarea mai mica e mai aproape
	glEnable(GL_CULL_FACE); // nu desenez fetele din spate
	glCullFace(GL_BACK); // fetele din spate
	glFrontFace(GL_CCW); // fata din fata e in sens trigonometric
}

void initModels() {
    room.LoadModel("models/room/room.obj");
    table.LoadModel("models/table/barber_table.obj");
    mirrorFrame.LoadModel("models/mirror/barber_mirror_frame.obj");
    mirrorGlass.LoadModel("models/mirror/barber_mirror_glass.obj");
    chair.LoadModel("models/barber_chair/barber_chair_3ds.obj");
    trimmer.LoadModel("models/27-hair-trimmer/Hair Trimmer.obj");
    pole.LoadModel("models/barberPole/barber_pole.obj");
    poleBracket.LoadModel("models/barberPole/pole_bracket.obj");
    hairStrand.LoadModel("models/hair/hair.obj");
}

void initShaders() {
	myBasicShader.loadShader(
        "shaders/basic.vert",
        "shaders/basic.frag");
    depthMapShader.loadShader(
        "shaders/depthMap.vert",
        "shaders/depthMap.frag");
}

void initUniforms() {
	myBasicShader.useShaderProgram();

    model = glm::mat4(1.0f);
	modelLoc = glGetUniformLocation(myBasicShader.shaderProgram, "model");

	// matricea view de la camera
	view = myCamera.getViewMatrix();
	viewLoc = glGetUniformLocation(myBasicShader.shaderProgram, "view");
	// trimit view la shader
    glUniformMatrix4fv(viewLoc, 1, GL_FALSE, glm::value_ptr(view));

    normalMatrix = glm::mat3(glm::inverseTranspose(view*model));
	normalMatrixLoc = glGetUniformLocation(myBasicShader.shaderProgram, "normalMatrix");

	// matricea de proiectie
	projection = glm::perspective(glm::radians(45.0f),
                               (float)myWindow.getWindowDimensions().width / (float)myWindow.getWindowDimensions().height,
                               0.1f, 50.0f);
	projectionLoc = glGetUniformLocation(myBasicShader.shaderProgram, "projection");
	// trimit proiectia la shader
	glUniformMatrix4fv(projectionLoc, 1, GL_FALSE, glm::value_ptr(projection));

	// directia luminii (spre soare)
	lightDir = glm::vec3(1.0f, 3.0f, 2.0f);
	lightDirLoc = glGetUniformLocation(myBasicShader.shaderProgram, "lightDir");
	// trimit directia la shader
	glUniform3fv(lightDirLoc, 1, glm::value_ptr(lightDir));

	// culoarea luminii
	lightColor = glm::vec3(1.0f, 1.0f, 1.0f); // lumina alba
	lightColorLoc = glGetUniformLocation(myBasicShader.shaderProgram, "lightColor");
	// trimit culoarea la shader
	glUniform3fv(lightColorLoc, 1, glm::value_ptr(lightColor));

    // lumina punctiforma (lampa sus, intre scaune)
    pointLightPos = glm::vec3(1.6f, 3.8f, -1.5f);
    pointLightPosLoc = glGetUniformLocation(myBasicShader.shaderProgram, "pointLightPos");
    glUniform3fv(pointLightPosLoc, 1, glm::value_ptr(pointLightPos));

    pointLightColor = glm::vec3(1.0f, 0.8f, 0.5f); // lumina galbuie
    pointLightColorLoc = glGetUniformLocation(myBasicShader.shaderProgram, "pointLightColor");
    glUniform3fv(pointLightColorLoc, 1, glm::value_ptr(pointLightColor));

    // spot deasupra scaunului 1, in jos
    spotLightPos = glm::vec3(0.0f, 4.0f, -2.2f);
    spotLightPosLoc = glGetUniformLocation(myBasicShader.shaderProgram, "spotLightPos");
    glUniform3fv(spotLightPosLoc, 1, glm::value_ptr(spotLightPos));

    spotLightDir = glm::vec3(0.0f, -1.0f, 0.0f);
    spotLightDirLoc = glGetUniformLocation(myBasicShader.shaderProgram, "spotLightDir");
    glUniform3fv(spotLightDirLoc, 1, glm::value_ptr(spotLightDir));

    spotLightColor = glm::vec3(1.0f, 1.0f, 1.0f); // lumina alba
    spotLightColorLoc = glGetUniformLocation(myBasicShader.shaderProgram, "spotLightColor");
    glUniform3fv(spotLightColorLoc, 1, glm::value_ptr(spotLightColor));

    spotLightOnLoc = glGetUniformLocation(myBasicShader.shaderProgram, "spotLightOn");
    dirLightOnLoc = glGetUniformLocation(myBasicShader.shaderProgram, "dirLightOn");
    pointLightOnLoc = glGetUniformLocation(myBasicShader.shaderProgram, "pointLightOn");
    fogOnLoc = glGetUniformLocation(myBasicShader.shaderProgram, "fogOn");
    flatShadingLoc = glGetUniformLocation(myBasicShader.shaderProgram, "flatShading");

    // harta de umbre e pe unitatea de textura 3
    glUniform1i(glGetUniformLocation(myBasicShader.shaderProgram, "shadowMap"), 3);
}

void initFBO() {
    // FBO si textura de adancime pentru umbre
    glGenFramebuffers(1, &shadowMapFBO);

    glGenTextures(1, &depthMapTexture);
    glBindTexture(GL_TEXTURE_2D, depthMapTexture);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_DEPTH_COMPONENT, SHADOW_WIDTH, SHADOW_HEIGHT, 0, GL_DEPTH_COMPONENT, GL_FLOAT, NULL);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    float borderColor[] = { 1.0f, 1.0f, 1.0f, 1.0f };
    glTexParameterfv(GL_TEXTURE_2D, GL_TEXTURE_BORDER_COLOR, borderColor);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_BORDER);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_BORDER);

    // leg textura de FBO
    glBindFramebuffer(GL_FRAMEBUFFER, shadowMapFBO);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, depthMapTexture, 0);
    glDrawBuffer(GL_NONE);
    glReadBuffer(GL_NONE);
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
}

glm::mat4 computeLightSpaceTrMatrix() {
    // lumina e ca o camera care se uita spre centrul scenei
    glm::vec3 target = glm::vec3(0.0f, 0.0f, -2.0f);
    glm::mat4 lightView = glm::lookAt(target + 15.0f * glm::normalize(lightDir), target, glm::vec3(0.0f, 1.0f, 0.0f));
    glm::mat4 lightProjection = glm::ortho(-10.0f, 10.0f, -10.0f, 10.0f, 0.1f, 30.0f);
    return lightProjection * lightView;
}

// trimite matricea model (si normalMatrix) si deseneaza obiectul
void drawObject(gps::Model3D& object, glm::mat4 objectModel, gps::Shader shader, bool depthPass) {
    shader.useShaderProgram();
    glUniformMatrix4fv(glGetUniformLocation(shader.shaderProgram, "model"), 1, GL_FALSE, glm::value_ptr(objectModel));
    if (!depthPass) {
        normalMatrix = glm::mat3(glm::inverseTranspose(view * objectModel));
        glUniformMatrix3fv(normalMatrixLoc, 1, GL_FALSE, glm::value_ptr(normalMatrix));
    }
    object.Draw(shader);
}

void renderObjects(gps::Shader shader, bool depthPass) {
    // camera (nu intra la umbre, altfel tavanul ar umbri tot)
    if (!depthPass) {
        drawObject(room, glm::mat4(1.0f), shader, depthPass);
    }

    // doua posturi: masa + oglinda, al doilea mutat cu 3.2 la dreapta
    for (int i = 0; i < 2; i++) {
        glm::mat4 m = glm::translate(glm::mat4(1.0f), glm::vec3(3.2f * i, 0.0f, 0.0f));
        drawObject(table, m, shader, depthPass);
        drawObject(mirrorFrame, m, shader, depthPass);
        drawObject(mirrorGlass, m, shader, depthPass);
    }

    // scaunul 1 (se roteste si se ridica)
    model = glm::translate(glm::mat4(1.0f), glm::vec3(0.0f, chairHeight, -2.2f));
    model = glm::rotate(model, glm::radians(180.0f + chairAngle), glm::vec3(0.0f, 1.0f, 0.0f));
    model = glm::scale(model, glm::vec3(0.02f));
    drawObject(chair, model, shader, depthPass);

    // scaunul 2
    model = glm::translate(glm::mat4(1.0f), glm::vec3(3.2f, 0.0f, -2.2f));
    model = glm::rotate(model, glm::radians(180.0f), glm::vec3(0.0f, 1.0f, 0.0f));
    model = glm::scale(model, glm::vec3(0.02f));
    drawObject(chair, model, shader, depthPass);

    // masina de tuns pe prima masa (blatul e la y = 0.9,
    // modelul incepe la y = -0.55, deci il ridic cu 0.55 * scale)
    model = glm::translate(glm::mat4(1.0f), glm::vec3(0.8f, 0.9f + 0.55f * 0.04f, -4.3f));
    model = glm::rotate(model, glm::radians(-35.0f), glm::vec3(0.0f, 1.0f, 0.0f));
    model = glm::scale(model, glm::vec3(0.04f));
    model = glm::translate(model, glm::vec3(2.16f, 0.0f, -1.47f)); // mut centrul modelului in origine
    drawObject(trimmer, model, shader, depthPass);

    // firele de par
    if (hairVisible) {
        for (int i = 0; i < NR_HAIRS; i++) {
            model = glm::translate(glm::mat4(1.0f), hairs[i].position);
            model = glm::rotate(model, glm::radians(hairs[i].angle), glm::vec3(0.0f, 1.0f, 0.0f));
            drawObject(hairStrand, model, shader, depthPass);
        }
    }

    // stalpul pe peretele din spate: in .obj e la x = 4,
    // il mut la x = -3.5 si il maresc de 1.3 ori
    glm::mat4 wallMount = glm::translate(glm::mat4(1.0f), glm::vec3(-3.5f, 1.2f, -6.95f));
    wallMount = glm::scale(wallMount, glm::vec3(1.3f));
    wallMount = glm::translate(wallMount, glm::vec3(-4.0f, -1.2f, 6.95f));
    drawObject(poleBracket, wallMount, shader, depthPass);

    model = glm::translate(wallMount, glm::vec3(4.0f, 1.45f, -6.2f));
    model = glm::rotate(model, glm::radians(poleAngle), glm::vec3(0.0f, 1.0f, 0.0f));
    drawObject(pole, model, shader, depthPass);
}

void renderScene() {
    // camera: prezentare sau camera normala
    if (presentation) {
        presentationAngle += 0.004f;
        glm::vec3 camPos = glm::vec3(4.5f * sin(presentationAngle), 2.0f, 2.0f + 2.5f * cos(presentationAngle)); // z intre -0.5 si 4.5, in fata scaunelor
        view = glm::lookAt(camPos, glm::vec3(1.6f, 1.2f, -3.0f), glm::vec3(0.0f, 1.0f, 0.0f));
    } else {
        view = myCamera.getViewMatrix();
    }

    // animatia stalpului
    poleAngle += 2.0f;

    // parul care cade
    updateHairs();

    glm::mat4 lightSpaceTrMatrix = computeLightSpaceTrMatrix();

    // 1. harta de adancime, vazuta din lumina
    depthMapShader.useShaderProgram();
    glUniformMatrix4fv(glGetUniformLocation(depthMapShader.shaderProgram, "lightSpaceTrMatrix"), 1, GL_FALSE, glm::value_ptr(lightSpaceTrMatrix));
    glViewport(0, 0, SHADOW_WIDTH, SHADOW_HEIGHT);
    glBindFramebuffer(GL_FRAMEBUFFER, shadowMapFBO);
    glClear(GL_DEPTH_BUFFER_BIT);
    renderObjects(depthMapShader, true);
    glBindFramebuffer(GL_FRAMEBUFFER, 0);

    // 2. scena normala, cu umbre
    glViewport(0, 0, myWindow.getWindowDimensions().width, myWindow.getWindowDimensions().height);
	glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);

    myBasicShader.useShaderProgram();
    glUniformMatrix4fv(viewLoc, 1, GL_FALSE, glm::value_ptr(view));
    glUniformMatrix4fv(glGetUniformLocation(myBasicShader.shaderProgram, "lightSpaceTrMatrix"), 1, GL_FALSE, glm::value_ptr(lightSpaceTrMatrix));
    glUniform1i(dirLightOnLoc, dirLightOn);
    glUniform1i(pointLightOnLoc, pointLightOn);
    glUniform1i(spotLightOnLoc, spotLightOn);
    glUniform1i(fogOnLoc, fogOn);
    glUniform1i(flatShadingLoc, flatShading);

    glActiveTexture(GL_TEXTURE3);
    glBindTexture(GL_TEXTURE_2D, depthMapTexture);

    renderObjects(myBasicShader, false);
}

void cleanup() {
    glDeleteTextures(1, &depthMapTexture);
    glDeleteFramebuffers(1, &shadowMapFBO);
    myWindow.Delete();
}

int main(int argc, const char * argv[]) {

    try {
        initOpenGLWindow();
    } catch (const std::exception& e) {
        std::cerr << e.what() << std::endl;
        return EXIT_FAILURE;
    }

    initOpenGLState();
	initModels();
	initShaders();
	initUniforms();
    initFBO();
    setWindowCallbacks();

    std::cout << "Controls: W A S D + mouse - camera, C - presentation, Q / E - rotate chair, Z / X - raise / lower chair" << std::endl;
    std::cout << "1 - solid, 2 - wireframe, 3 - points, 4 - flat / smooth, K - sun, L - lamp, J - spot light, F - fog, H - haircut, ESC - exit" << std::endl;

	glCheckError();
	// bucla principala
	while (!glfwWindowShouldClose(myWindow.getWindow())) {
        processMovement();
	    renderScene();

		glfwPollEvents();
		glfwSwapBuffers(myWindow.getWindow());

		glCheckError();
	}

	cleanup();

    return EXIT_SUCCESS;
}
