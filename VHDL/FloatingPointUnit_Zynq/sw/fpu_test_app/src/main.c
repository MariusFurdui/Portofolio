#include <stdint.h>
#include "xil_printf.h"
#include "xil_io.h"
#include "xparameters.h"
#include "sleep.h"

#define GPIO_CTRL_ADDR   XPAR_AXI_GPIO_CTRL_BASEADDR
#define GPIO_A_ADDR      XPAR_AXI_GPIO_A_BASEADDR
#define GPIO_B_ADDR      XPAR_AXI_GPIO_B_BASEADDR
#define GPIO_RESULT_ADDR XPAR_AXI_GPIO_RESULT_BASEADDR
#define GPIO_STATUS_ADDR XPAR_AXI_GPIO_STATUS_BASEADDR

#define OP_ADD 0x0U
#define OP_SUB 0x1U
#define OP_MUL 0x2U
#define OP_DIV 0x3U

#define RND_RNE 0x0U
#define RND_RTZ 0x1U
#define RND_RUP 0x2U
#define RND_RDN 0x3U

#define STATUS_READY_MASK   (1U << 0)
#define STATUS_NAN_MASK     (1U << 1)
#define STATUS_DIVZERO_MASK (1U << 2)
#define STATUS_OVF_MASK     (1U << 3)
#define STATUS_UDF_MASK     (1U << 4)

typedef union {
    float f;
    uint32_t u;
} float_bits_t;

static void print_float_val(float val) {
    float_bits_t fb;
    fb.f = val;
    uint32_t exp = (fb.u >> 23) & 0xFFU;
    uint32_t frac = fb.u & 0x7FFFFFU;
    int sign = (fb.u >> 31) & 0x1U;

    if (exp == 0xFFU) {
        if (frac != 0) {
            xil_printf("NaN");
        } else {
            xil_printf("%sInf", sign ? "-" : "+");
        }
        return;
    }
    if (exp == 0 && frac == 0) {
        xil_printf("%s0.000000", sign ? "-" : "");
        return;
    }

    if (sign) {
        xil_printf("-");
        val = -val;
    }

    /* numere foarte mari / foarte mici*/
    int exp10 = 0;
    int sci = (val >= 1000000.0f || val < 0.0001f);
    if (sci) {
        while (val >= 10.0f) { val /= 10.0f; exp10++; }
        while (val < 1.0f)   { val *= 10.0f; exp10--; }
    }

    uint32_t int_part = (uint32_t)val;
    uint32_t frac_part = (uint32_t)((val - (float)int_part) * 1000000.0f + 0.5f);
    if (frac_part >= 1000000U) {
        int_part++;
        frac_part -= 1000000U;
    }
    /* xil_printf nu suporta %lu / %f -> folosim %u */
    xil_printf("%u.%06u", (unsigned int)int_part, (unsigned int)frac_part);
    if (sci) {
        xil_printf("e%d", exp10);
    }
}

float fpu_compute(float a, float b, uint8_t op, uint8_t rnd, uint32_t *status_out) {
    float_bits_t op_a, op_b, res;
    op_a.f = a;
    op_b.f = b;

    Xil_Out32(GPIO_A_ADDR, op_a.u);
    Xil_Out32(GPIO_B_ADDR, op_b.u);

    uint32_t ctrl_base = (((uint32_t)rnd & 0x3U) << 3) | (((uint32_t)op & 0x3U) << 1);

    /* Handshake: start=1 si il TINEM sus pana cand FPU-ul raspunde cu ready=1.
       (Daca am cobori start inainte, FSM-ul trece din DONE in IDLE si ready
       revine la 0 -> nu l-am mai vedea niciodata.) */
    Xil_Out32(GPIO_CTRL_ADDR, ctrl_base | 0x1U);

    uint32_t status = 0;
    uint32_t timeout = 1000000U;
    do {
        status = Xil_In32(GPIO_STATUS_ADDR);
        timeout--;
    } while (((status & STATUS_READY_MASK) == 0U) && (timeout > 0U));

    if (timeout == 0U) {
        xil_printf("[EROARE] Timeout ready=1! Status=0x%02X\r\n", (unsigned int)status);
    }

    /* ready=1 -> rezultatul si flag-urile sunt stabile, le citim */
    res.u = Xil_In32(GPIO_RESULT_ADDR);
    if (status_out != NULL) {
        *status_out = status;
    }

    /* coboram start -> FSM revine in IDLE; asteptam ready=0 inainte de
       urmatoarea operatie */
    Xil_Out32(GPIO_CTRL_ADDR, ctrl_base);
    timeout = 1000U;
    while (((Xil_In32(GPIO_STATUS_ADDR) & STATUS_READY_MASK) != 0U) && (timeout > 0U)) {
        timeout--;
    }

    return res.f;
}

void run_test_case(const char *label, float a, float b, uint8_t op, uint8_t rnd) {
    uint32_t status = 0;
    float_bits_t fa, fb, fres;
    fa.f = a;
    fb.f = b;

    fres.f = fpu_compute(a, b, op, rnd, &status);

    xil_printf("%-21s | A=0x%08X (", label, (unsigned int)fa.u);
    print_float_val(a);
    xil_printf(") | B=0x%08X (", (unsigned int)fb.u);
    print_float_val(b);
    xil_printf(") -> RES=0x%08X (", (unsigned int)fres.u);
    print_float_val(fres.f);
    xil_printf(") | NaN=%d DIV0=%d OVF=%d UDF=%d\r\n",
               (status & STATUS_NAN_MASK) ? 1 : 0,
               (status & STATUS_DIVZERO_MASK) ? 1 : 0,
               (status & STATUS_OVF_MASK) ? 1 : 0,
               (status & STATUS_UDF_MASK) ? 1 : 0);
}

#define GTIMER_LO    0xF8F00200U
#define GTIMER_HI    0xF8F00204U
#define GTIMER_CTRL  0xF8F00208U
#define TIMER_HZ     ((uint64_t)XPAR_CPU_CORE_CLOCK_FREQ_HZ / 2U)

static void timer_init(void) {
    Xil_Out32(GTIMER_CTRL, Xil_In32(GTIMER_CTRL) | 0x1U);   /* bit 0 = enable */
}

static uint64_t timer_now(void) {
    uint32_t hi, lo, hi2;
    do {                                   /* citire sigura a celor 2 jumatati */
        hi  = Xil_In32(GTIMER_HI);
        lo  = Xil_In32(GTIMER_LO);
        hi2 = Xil_In32(GTIMER_HI);
    } while (hi != hi2);
    return ((uint64_t)hi << 32) | lo;
}

/* afiseaza durata medie a unei operatii, in ns cu o zecimala */
static void print_ns(uint64_t ticks, uint32_t n) {
    uint32_t ns_x10 = (uint32_t)((ticks * 10000000000ULL) / TIMER_HZ / n);
    xil_printf("%5u.%u ns", (unsigned int)(ns_x10 / 10U), (unsigned int)(ns_x10 % 10U));
}

static uint32_t arm_rmode(uint8_t rnd) {
    switch (rnd) {
        case RND_RTZ: return 3U;
        case RND_RUP: return 1U;
        case RND_RDN: return 2U;
        default:      return 0U;
    }
}

static void arm_set_rounding(uint8_t rnd) {
#if defined(__arm__)
    uint32_t fpscr;
    __asm__ volatile ("vmrs %0, fpscr" : "=r"(fpscr) : : "memory");
    fpscr = (fpscr & ~(3U << 22)) | (arm_rmode(rnd) << 22);
    __asm__ volatile ("vmsr fpscr, %0" : : "r"(fpscr) : "memory");
#else
    (void)arm_rmode(rnd);
#endif
}

static float arm_compute(float a, float b, uint8_t op) {
    volatile float va = a, vb = b;
    switch (op) {
        case OP_ADD: return va + vb;
        case OP_SUB: return va - vb;
        case OP_MUL: return va * vb;
        default:     return va / vb;
    }
}


#define N_RANDOM 1000U

static uint32_t rng_state = 12345U;
static uint32_t rng_next(void) {
    rng_state = rng_state * 1664525U + 1013904223U;      /* LCG clasic */
    return rng_state;
}

static float random_float(void) {
    float_bits_t f;
    uint32_t r1 = rng_next();
    uint32_t r2 = rng_next();
    uint32_t sign = r1 >> 31;
    uint32_t exp  = 70U + (r1 % 115U);                    /* 70..184 */
    uint32_t frac = r2 & 0x7FFFFFU;
    f.u = (sign << 31) | (exp << 23) | frac;
    return f.f;
}

static void run_random_test(void) {
    static const char *op_name[4]  = {"ADD", "SUB", "MUL", "DIV"};
    static const char *rnd_name[4] = {"RNE", "RTZ", "RUP", "RDN"};
    uint32_t total = 0, errors_total = 0;

    xil_printf("\r\n    Test aleator: FPU propriu vs FPU ARM (%u perechi / caz)\r\n",
               (unsigned int)N_RANDOM);

    for (uint8_t rnd = 0; rnd < 4U; rnd++) {
        arm_set_rounding(rnd);
        for (uint8_t op = 0; op < 4U; op++) {
            uint32_t errors = 0;
            for (uint32_t i = 0; i < N_RANDOM; i++) {
                float_bits_t a, b, hw, sw;
                a.f  = random_float();
                b.f  = random_float();
                hw.f = fpu_compute(a.f, b.f, op, rnd, NULL);
                sw.f = arm_compute(a.f, b.f, op);
                if (hw.u != sw.u) {
                    if (errors < 3U) {
                        xil_printf("  DIFERENTA %s %s: A=0x%08X B=0x%08X HW=0x%08X ARM=0x%08X\r\n",
                                   op_name[op], rnd_name[rnd],
                                   (unsigned int)a.u, (unsigned int)b.u,
                                   (unsigned int)hw.u, (unsigned int)sw.u);
                    }
                    errors++;
                }
            }
            xil_printf("  %s %s: %u/%u identice\r\n", op_name[op], rnd_name[rnd],
                       (unsigned int)(N_RANDOM - errors), (unsigned int)N_RANDOM);
            total += N_RANDOM;
            errors_total += errors;
        }
    }
    arm_set_rounding(RND_RNE);

    xil_printf("  TOTAL: %u teste, %u diferente\r\n",
               (unsigned int)total, (unsigned int)errors_total);
}


#define N_BENCH 10000U

static void run_timing(void) {
    static const char *op_name[4] = {"ADD", "SUB", "MUL", "DIV"};
    static const float ta[4] = {12.5f, 10.0f, 2.5f, 22.0f};
    static const float tb[4] = { 3.25f, 15.5f, -4.2f, 7.0f};
    volatile float sink;
    volatile uint32_t sink_u;
    uint64_t t0, t1;

    xil_printf("\r\n    Masuratori de timp (medie pe %u operatii, timer %u Hz)\r\n",
               (unsigned int)N_BENCH, (unsigned int)TIMER_HZ);

    /* 1. costul unui acces pe magistrala AXI */
    t0 = timer_now();
    for (uint32_t i = 0; i < N_BENCH; i++) {
        sink_u = Xil_In32(GPIO_STATUS_ADDR);
    }
    t1 = timer_now();
    xil_printf("  O citire AXI GPIO        : ");
    print_ns(t1 - t0, N_BENCH);
    xil_printf("\r\n");

    t0 = timer_now();
    for (uint32_t i = 0; i < N_BENCH; i++) {
        Xil_Out32(GPIO_A_ADDR, i);
    }
    t1 = timer_now();
    xil_printf("  O scriere AXI GPIO       : ");
    print_ns(t1 - t0, N_BENCH);
    xil_printf("\r\n\r\n");

    /* 2. HW vs SW, masurate identic: o functie apelata in bucla,
          cu operatia ca parametru (fpu_compute vs arm_compute) */
    xil_printf("  Op  | FPU propriu (HW+AXI) | FPU ARM (SW) | Raport HW/SW\r\n");
    for (uint8_t op = 0; op < 4U; op++) {
        uint64_t t_hw, t_sw;

        t0 = timer_now();
        for (uint32_t i = 0; i < N_BENCH; i++) {
            sink = fpu_compute(ta[op], tb[op], op, RND_RNE, NULL);
        }
        t1 = timer_now();
        t_hw = t1 - t0;

        t0 = timer_now();
        for (uint32_t i = 0; i < N_BENCH; i++) {
            sink = arm_compute(ta[op], tb[op], op);
        }
        t1 = timer_now();
        t_sw = t1 - t0;
        if (t_sw == 0U) {
            t_sw = 1U;
        }

        uint32_t ratio_x10 = (uint32_t)((t_hw * 10U) / t_sw);
        xil_printf("  %s |       ", op_name[op]);
        print_ns(t_hw, N_BENCH);
        xil_printf("     |  ");
        print_ns(t_sw, N_BENCH);
        xil_printf("  |  x%u.%u\r\n", (unsigned int)(ratio_x10 / 10U), (unsigned int)(ratio_x10 % 10U));
    }

    xil_printf("\r\n  Accese AXI per operatie HW: 4 scrieri (A, B, start=1, start=0)\r\n");
    xil_printf("  + 3 citiri (status, rezultat, status dupa start=0) = 7 accese\r\n");

    xil_printf("\r\n  Latenta teoretica a nucleului FPU (50 MHz, 20 ns/ciclu):\r\n");
    xil_printf("  ADD/SUB ~6 cicluri = 120 ns | MUL ~5 = 100 ns | DIV ~32 = 640 ns\r\n");
    (void)sink;
    (void)sink_u;
}

int main(void) {
    timer_init();
    xil_printf("\r\n    TESTARE HARDWARE FPU ZYBO Z7-10\r\n\r\n");

    run_test_case("ADD (12.5 + 3.25)",     12.5f,     3.25f,    OP_ADD, RND_RNE);
    run_test_case("SUB (10.0 - 15.5)",     10.0f,     15.5f,    OP_SUB, RND_RNE);
    run_test_case("MUL (2.5 * -4.2)",      2.5f,      -4.2f,    OP_MUL, RND_RNE);
    run_test_case("DIV (22.0 / 7.0)",      22.0f,     7.0f,     OP_DIV, RND_RNE);

    xil_printf("\r\n    Testare moduri de rotunjire (1.0 / 3.0)\r\n");
    run_test_case("DIV RNE (1/3)",         1.0f,      3.0f,     OP_DIV, RND_RNE);
    run_test_case("DIV RTZ (1/3)",         1.0f,      3.0f,     OP_DIV, RND_RTZ);
    run_test_case("DIV RDN (-1/3)",        -1.0f,     3.0f,     OP_DIV, RND_RDN);
    run_test_case("DIV RUP (1/3)",         1.0f,      3.0f,     OP_DIV, RND_RUP);

    xil_printf("\r\n    Testare flag-uri de exceptie\r\n");
    run_test_case("DIV ZERO (5 / 0)",      5.0f,      0.0f,     OP_DIV, RND_RNE);
    run_test_case("NAN (0 / 0)",           0.0f,      0.0f,     OP_DIV, RND_RNE);
    run_test_case("OVERFLOW (1e38*1e10)",  1.0e38f,   1.0e10f,  OP_MUL, RND_RNE);
    run_test_case("UNDERFLOW(1e-30/1e10)", 1.0e-30f,  1.0e10f,  OP_DIV, RND_RNE);

    run_random_test();
    run_timing();

    xil_printf("\r\n    TESTE FINALIZATE\r\n");
    while (1) {}
    return 0;
}