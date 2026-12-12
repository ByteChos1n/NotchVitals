double sensor(unsigned index);
double cpuUsage(int reset);
double diagnosticCPU(int reset);
double memoryUsed(void);
double swapUsed(void);
int networkTotals(double *received, double *sent);
double processUsage(int reset, double *memoryMB);
