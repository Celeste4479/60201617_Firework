Shader "Firework/Night Panorama"
{
    Properties
    {
        [NoScaleOffset] _Panorama("Night sky image", 2D) = "black" {}
        _Rotation("Sky rotation", Range(0,360)) = 0
        _Exposure("Sky brightness", Range(0,3)) = 1
        _Saturation("Sky saturation", Range(0,2)) = 1
        _LowestElevation("Image bottom elevation", Range(-45,0)) = -10
        _GroundFadeDegrees("Below-horizon fade", Range(1,60)) = 25
        [HDR] _BelowHorizonColor("Below-horizon colour", Color) = (0.008,0.014,0.035,1)
    }
    SubShader
    {
        Tags { "RenderPipeline"="UniversalPipeline" "Queue"="Background" "RenderType"="Background" "PreviewType"="Skybox" }
        Cull Off ZWrite Off
        Pass
        {
            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            TEXTURE2D(_Panorama); SAMPLER(sampler_Panorama);
            CBUFFER_START(UnityPerMaterial)
                float _Rotation, _Exposure, _Saturation, _LowestElevation, _GroundFadeDegrees;
                float4 _BelowHorizonColor;
            CBUFFER_END
            struct Attributes { float4 positionOS:POSITION; UNITY_VERTEX_INPUT_INSTANCE_ID };
            struct Varyings { float4 positionCS:SV_POSITION; float3 direction:TEXCOORD0; UNITY_VERTEX_OUTPUT_STEREO };
            Varyings vert(Attributes input)
            {
                Varyings output;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);
                output.positionCS=TransformObjectToHClip(input.positionOS.xyz);
                output.direction=input.positionOS.xyz;
                return output;
            }
            half4 frag(Varyings input):SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                float3 direction=normalize(input.direction);
                float elevation=asin(clamp(direction.y,-1,1))*(180.0/PI);
                float bearing=atan2(direction.x,direction.z)*(180.0/PI)+_Rotation;
                float2 uv=float2(frac(bearing/360.0),saturate((elevation-_LowestElevation)/(90.0-_LowestElevation)));
                float3 colour=SAMPLE_TEXTURE2D_LOD(_Panorama,sampler_Panorama,uv,0).rgb;
                float luminance=dot(colour,float3(0.2126,0.7152,0.0722));
                colour=max(lerp(luminance.xxx,colour,_Saturation),0);
                float lower=1-smoothstep(_LowestElevation-_GroundFadeDegrees,_LowestElevation,elevation);
                colour=lerp(colour,_BelowHorizonColor.rgb,lower);
                return half4(colour*_Exposure,1);
            }
            ENDHLSL
        }
    }
    FallBack Off
}
