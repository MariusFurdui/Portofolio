#version 410 core

in vec3 fPosition;
in vec3 fNormal;
in vec2 fTexCoords;
in vec4 fragPosLightSpace;

out vec4 fColor;

// matrici
uniform mat4 model;
uniform mat4 view;
uniform mat3 normalMatrix;
// lumina directionala
uniform vec3 lightDir;
uniform vec3 lightColor;
uniform int dirLightOn;
// lumina punctiforma (lampa)
uniform vec3 pointLightPos;
uniform vec3 pointLightColor;
uniform int pointLightOn;
// spot (deasupra scaunului 1)
uniform vec3 spotLightPos;
uniform vec3 spotLightDir;
uniform vec3 spotLightColor;
uniform int spotLightOn;
// texturi
uniform sampler2D diffuseTexture;
uniform sampler2D specularTexture;
uniform sampler2D shadowMap;
// optiuni
uniform int fogOn;
uniform int flatShading;

// componentele luminii
vec3 ambient;
float ambientStrength = 0.2f;
vec3 diffuse;
vec3 specular;
float specularStrength = 0.5f;

// atenuarea
float constant = 1.0f;
float linear = 0.09f;
float quadratic = 0.032f;

vec3 computeNormalEye(vec4 fPosEye)
{
    if (flatShading == 1) {
        // o singura normala pe tot triunghiul
        return normalize(cross(dFdx(fPosEye.xyz), dFdy(fPosEye.xyz)));
    }
    return normalize(normalMatrix * fNormal);
}

void computeDirLight(vec4 fPosEye, vec3 normalEye)
{
    // directia luminii
    vec3 lightDirN = vec3(normalize(view * vec4(lightDir, 0.0f)));

    // directia spre ochi (in eye space ochiul e in origine)
    vec3 viewDir = normalize(- fPosEye.xyz);

    // ambient
    ambient = ambientStrength * lightColor;

    // difuz
    diffuse = max(dot(normalEye, lightDirN), 0.0f) * lightColor;

    // specular (Blinn-Phong: vectorul half intre lumina si ochi)
    vec3 halfVector = normalize(lightDirN + viewDir);
    float specCoeff = pow(max(dot(normalEye, halfVector), 0.0f), 32);
    specular = specularStrength * specCoeff * lightColor;
}

void computePointLight(vec4 fPosEye, vec3 normalEye)
{
    // pozitia luminii in eye space
    vec3 lightPosEye = vec3(view * vec4(pointLightPos, 1.0f));
    vec3 lightDirN = normalize(lightPosEye - fPosEye.xyz);
    vec3 viewDir = normalize(- fPosEye.xyz);

    // atenuare
    float dist = length(lightPosEye - fPosEye.xyz);
    float att = 1.0f / (constant + linear * dist + quadratic * (dist * dist));

    vec3 halfVector = normalize(lightDirN + viewDir);
    float specCoeff = pow(max(dot(normalEye, halfVector), 0.0f), 32);

    ambient += att * ambientStrength * pointLightColor;
    diffuse += att * max(dot(normalEye, lightDirN), 0.0f) * pointLightColor;
    specular += att * specularStrength * specCoeff * pointLightColor;
}

void computeSpotLight(vec4 fPosEye, vec3 normalEye)
{
    // ca lumina punctiforma, dar doar intr-un con
    vec3 lightPosEye = vec3(view * vec4(spotLightPos, 1.0f));
    vec3 spotDirEye = normalize(vec3(view * vec4(spotLightDir, 0.0f)));
    vec3 lightDirN = normalize(lightPosEye - fPosEye.xyz);
    vec3 viewDir = normalize(- fPosEye.xyz);

    // cosinusul unghiului dintre directia spotului si fragment
    float theta = dot(lightDirN, -spotDirEye);
    float cutOff = cos(radians(20.0f));       // aici lumina e maxima
    float outerCutOff = cos(radians(30.0f));  // dupa asta nu mai e lumina
    float intensity = clamp((theta - outerCutOff) / (cutOff - outerCutOff), 0.0f, 1.0f);

    // atenuare
    float dist = length(lightPosEye - fPosEye.xyz);
    float att = 1.0f / (constant + linear * dist + quadratic * (dist * dist));

    vec3 halfVector = normalize(lightDirN + viewDir);
    float specCoeff = pow(max(dot(normalEye, halfVector), 0.0f), 32);

    diffuse += intensity * att * max(dot(normalEye, lightDirN), 0.0f) * spotLightColor;
    specular += intensity * att * specularStrength * specCoeff * spotLightColor;
}

float computeShadow(vec3 normalEye)
{
    // impartire la w
    vec3 normalizedCoords = fragPosLightSpace.xyz / fragPosLightSpace.w;
    // aduc in [0,1]
    normalizedCoords = normalizedCoords * 0.5f + 0.5f;
    if (normalizedCoords.z > 1.0f)
        return 0.0f;

    float closestDepth = texture(shadowMap, normalizedCoords.xy).r;
    float currentDepth = normalizedCoords.z;
    // bias mai mare pe suprafetele inclinate (scapa de shadow acne)
    vec3 lightDirN = vec3(normalize(view * vec4(lightDir, 0.0f)));
    float bias = max(0.01f * (1.0f - dot(normalEye, lightDirN)), 0.002f);
    float shadow = currentDepth - bias > closestDepth ? 1.0f : 0.0f;
    return shadow;
}

float computeFog(vec4 fPosEye)
{
    float fogDensity = 0.08f;
    float fragmentDistance = length(fPosEye);
    float fogFactor = exp(-pow(fragmentDistance * fogDensity, 2));
    return clamp(fogFactor, 0.0f, 1.0f);
}

void main()
{
    vec4 fPosEye = view * model * vec4(fPosition, 1.0f);
    vec3 normalEye = computeNormalEye(fPosEye);

    ambient = vec3(0.0f);
    diffuse = vec3(0.0f);
    specular = vec3(0.0f);

    if (dirLightOn == 1) {
        computeDirLight(fPosEye, normalEye);
        // umbra scade doar difuzul si specularul soarelui
        float shadow = computeShadow(normalEye);
        diffuse = (1.0f - shadow) * diffuse;
        specular = (1.0f - shadow) * specular;
    }

    if (pointLightOn == 1) {
        computePointLight(fPosEye, normalEye);
    }

    if (spotLightOn == 1) {
        computeSpotLight(fPosEye, normalEye);
    }

    // culoarea finala
    vec3 color = min((ambient + diffuse) * texture(diffuseTexture, fTexCoords).rgb + specular * texture(specularTexture, fTexCoords).rgb, 1.0f);

    if (fogOn == 1) {
        vec4 fogColor = vec4(0.5f, 0.5f, 0.5f, 1.0f);
        color = mix(fogColor.rgb, color, computeFog(fPosEye));
    }

    fColor = vec4(color, 1.0f);
}
